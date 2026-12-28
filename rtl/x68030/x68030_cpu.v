//--------------------------------------------------------------------------//
// x68030_cpu.v - AP68030 on the X68000 core's 68000-shaped bus             //
//                                                                          //
// The X68000 core was built around fx68k: one bus master with AS, UDS,     //
// LDS, R/W, a 24-bit address and a 16-bit data bus, terminated by DTACK.   //
// This module puts the AP68030 (pin-level MC68030) on that bus the way the  //
// X68030's own glue does: every device answers as a 16-bit port (DSACK1),  //
// and the processor splits longword and misaligned operands into word and  //
// byte cycles itself (dynamic bus sizing, MC68030UM 7.2.1).                //
//                                                                          //
// What the bridge adds to a plain protocol converter:                      //
//                                                                          //
// * Timing against sys_ce.  The X68000 devices and the DMAC sample the bus //
//   on sys_ce (one clock in four).  A cycle starts only on a clock without //
//   sys_ce, so the DMAC never decides to take the bus in the same clock    //
//   the processor starts a cycle, and AS stays negated until one sys_ce    //
//   has seen it negated, so every device sees each cycle end.              //
//                                                                          //
// * cpu_idle.  The DMAC takes the bus at the rising edge of AS.  A 68000   //
//   makes one every few clocks; a 68030 running from its caches can leave  //
//   the bus idle for a long time.  cpu_idle tells the DMAC that the bus is //
//   free (DMA63450's cpu_idle input).                                      //
//                                                                          //
// * Interrupt acknowledge.  The core autovectors every interrupt (fx68k's  //
//   VPA is asserted in CPU space) and INTcont then redirects the 68000's   //
//   autovector table fetch ($64-$7F) to the device's vector.  That needs   //
//   VBR = 0 and a 68000's exception sequence.  Here the 68030's IACK cycle //
//   is answered with the vector number: the bridge arms INTcont (FC = 7),  //
//   runs the two word reads of the autovector entry that INTcont expects   //
//   (they acknowledge the device as before), takes the vector number from  //
//   the address INTcont puts on the bus, and returns it as an 8-bit port.  //
//   INTcont pulses the device's acknowledge between the first and second   //
//   DTACK after those reads and holds off vector updates until the second. //
//   A 68000 gave it those edges with its stack pushes; here the following  //
//   accesses may all go to the native port, so the bridge runs two dummy   //
//   word reads of $000000 before it answers the processor.                 //
//   The processor then fetches VBR + 4 * vector itself, so VBR may move.   //
//                                                                          //
// * Bus errors that the 24-bit bus cannot see: CPU space other than IACK   //
//   (coprocessor cycles: no FPU fitted, the processor takes an F-line      //
//   exception; breakpoint acknowledge) and, with HIGH_BERR, A31-A24 not    //
//   zero.  The X68030 does not decode A31-A24: its 16 MB repeat through    //
//   the 4 GB space (MAME, XEiJ and pix68k agree, and software such as      //
//   PCM8A reaches I/O at $FFExxxxx), so HIGH_BERR is 0 by default.         //
//                                                                          //
// * Cache inhibit (CIIN) for $C00000-$EFFFFF: graphics and text VRAM,      //
//   I/O and SRAM.  Main RAM and the ROMs are cachable.                     //
//                                                                          //
// * Data cache snoop of DMAC writes (the X68030 has none and relies on     //
//   software; snooping only removes stale data and changes nothing else).  //
//                                                                          //
// Read-modify-write (TAS, CAS) is run as separate cycles: the X68000 core  //
// does not lock the bus for fx68k's TAS either.                            //
//                                                                          //
// FAST = 1: main RAM ($000000-$BFFFFF) and ROM reads ($F00000-$FFFFFF)     //
// bypass the X68000 bus.  They take the AP68030's native port (FAST_PORT): //
// one request per longword, or four longwords for a cache line fill        //
// (burst), served here straight from the memory controller's CPU port      //
// (memcont's b_ port, which the memory map otherwise drives) and answered  //
// as 32-bit data.  The memory map's own address mapping for these ranges   //
// is the identity (SDRAM word address = A23-A1), so fr_addr is that too.   //
// What stays on the X68000 bus: everything else, CPU space, writes to ROM  //
// (ignored there), read-modify-write, and every access while the IPL ROM   //
// is mapped at $000000 (after a reset or the RESET instruction, until the  //
// first access with A23 set, as X68mmapCV's IPLen).                        //
//                                                                          //
// The CPU port of the memory controller works at the X68000 bus rate: its  //
// ack is b_ack_q (sampled at sys_ce) AND the current request's hit, and a  //
// write is taken into the write cache at a sys_ce clock.  So:              //
// * a read word is taken at least two clocks after its address (the block  //
//   cache RAM reads on the clock edge) with ack high; within a cache line  //
//   the address steps on with the read held, two clocks a word on hits;    //
// * a write word is held through a sys_ce, and is done when ack is high    //
//   in the clock after that sys_ce (b_ack_q then holds that write's hit).  //
// The port is taken only when the X68000 bus is free (the same rule as a   //
// bus cycle: not on sys_ce, the DMAC not owning it), cpu_idle stays low    //
// while it is held, and after each request cpu_idle is high for a sys_ce,  //
// so the DMAC is never kept off the bus for more than one request.         //
//--------------------------------------------------------------------------//

module x68030_cpu
#(
	parameter HIGH_BERR = 0,   // 1: A31-A24 != 0 is a bus error, 0: ignored (X68030)
	parameter MMU = 0,         // 1: the MC68030 with its MMU, 0: the MC68EC030 (X68030)
	parameter COPRO = 0,       // 1: the AP68030's coprocessor interface (no coprocessor
	                           // is on this bus: every CpID 1-7 access is a bus error)
	parameter FAST = 0,        // 1: main RAM and ROM reads through the native port and
	                           // the memory controller's CPU port (fr_*)
	parameter XMEM = 0,        // 1: $01000000-$07FFFFFF is memory (x68030_xmem; needs L2)
	parameter L2 = 0,          // 1: x68030_l2 between the native port and those requests,
	                           // and the MMU's table searches in main RAM through them
	parameter L2SB = 9,        // its size: 32 bytes << L2SB (9: 16 KB, 12: 128 KB)
	parameter L2OPT = 0        // 1 (with L2 0): x68030_l2 there while l2_en is 1; without it
	                           // everything is, clock for clock, as with L2OPT 0
)
(
	input             clk,         // sysclk (40 MHz)
	input             sys_ce,      // X68000 bus tick (one clock in four)
	input       [1:0] speed,       // 0: 10 MHz, 1: 20 MHz, 2: 25 MHz, 3: 40 MHz
	input             l2_en,       // L2OPT: may change at any time
	input             reset_n,
	output            reset_out_n, // RESET instruction

	// X68000 bus, as fx68k drives it
	output reg        as_n,
	output reg        rw_n,        // 1 = read
	output reg        uds_n,
	output reg        lds_n,
	output reg  [2:0] fc,
	output reg [23:1] eab,
	output reg [15:0] dout,
	input      [15:0] din,
	input             dtack_n,
	input             berr_n,
	input       [2:0] ipl_n,
	input             dma_busy,    // dma_bconte: the DMAC owns the bus
	output            cpu_idle,    // to the DMAC: the bus may be taken now
	input      [23:0] vec_addr,    // INTcont's address output (int_addr)

	// DMAC write snoop
	input             dma_wr,      // level: a DMAC write cycle is on the bus
	input      [23:0] dma_addr,

	// FAST: the memory controller's CPU port (memcont b_*), while fr_act
	output reg        fr_act,
	output reg [23:1] fr_addr,
	output reg        fr_rd,
	output reg  [1:0] fr_wr,       // [1]: D15-D8, [0]: D7-D0
	output reg [15:0] fr_wdat,
	input      [15:0] fr_rdat,
	input             fr_ack,

	// XMEM: a client port of the DDR3 (tvram_ddr xm_*)
	output            xm_rd,
	output            xm_we,
	output     [28:0] xm_addr,
	output     [63:0] xm_din,
	output      [7:0] xm_be,
	input     [127:0] xm_dout,
	input             xm_done,

	// observation
	output     [31:0] dbg_pc,
	output     [31:0] dbg_vbr,
	output     [31:0] dbg_cacr,
	output            dbg_halted
);

//---------------------------------------------------------------------------
// processor clock enable
//---------------------------------------------------------------------------
reg  [2:0] ce_ph = 3'd0;
reg        cpu_ce = 1'b1;
wire [7:0] ce_25 = 8'b0101_1011;                               // 5 of 8: 25 MHz from 40
always @(posedge clk) begin
	ce_ph <= ce_ph + 3'd1;
	case (speed)
		2'd0: cpu_ce <= (ce_ph[1:0] == 2'd3);                  // 1 of 4
		2'd1: cpu_ce <= ce_ph[0];                              // 1 of 2
		2'd2: cpu_ce <= ce_25[ce_ph];
		default: cpu_ce <= 1'b1;
	endcase
end

//---------------------------------------------------------------------------
// the processor
//---------------------------------------------------------------------------
wire [31:0] cpu_a, cpu_d_o;
wire  [2:0] cpu_fc;
wire  [1:0] cpu_siz;
wire        cpu_rw, cpu_as_n, cpu_ds_n, cpu_rst_oe;
reg  [31:0] cpu_d_i;
reg         dsack0_n, dsack1_n, cpu_berr_n, cpu_ciin_n;

// DMAC write snoop: one pulse per DMAC write cycle
reg         dma_wr_l;
reg  [23:0] snp_a;
reg         snp_we;
always @(posedge clk) begin
	dma_wr_l <= dma_wr;
	snp_we   <= dma_wr & ~dma_wr_l;
	snp_a    <= dma_addr;
end

// native port
wire        fast_req, fast_rw, fast_burst;
wire [31:0] fast_addr, fast_wdata;
wire  [2:0] fast_fc;
wire  [3:0] fast_be;
wire        fast_match, fast_ready;
wire        fast_xmem = (XMEM != 0) && fast_addr[31:27] == 5'd0 && fast_addr[26:24] != 3'd0;
reg         fvalid, flast;
reg   [1:0] fword;
reg  [31:0] frdata;
wire        p_ready, p_valid, p_last;      // the answers, as the processor gets them
wire  [1:0] p_word;
wire [31:0] p_rdata;

// with x68030_l2 (the X68030MMU build) larger first-level caches too: 1 KB
// (2 KB with the large x68030_l2) for instructions, 4 KB for data
ap030_top #(.USE_CE(1), .EC030(MMU ? 0 : 1), .COPRO(COPRO), .FAST_PORT(FAST), .FAST_TABLE(L2),
            .LEAN(L2), .STORE_NEXT(L2), .IC_LB(L2 ? (L2SB > 9 ? 7 : 6) : 4), .DC_LB(L2 ? 8 : 4)) cpu
(
	.clk(clk), .ce(cpu_ce),
	.a(cpu_a), .fc(cpu_fc), .siz(cpu_siz), .rw(cpu_rw), .rmc_n(),
	.as_n(cpu_as_n), .ds_n(cpu_ds_n), .dben_n(), .ecs_n(), .ocs_n(),
	.ciout_n(), .cbreq_n(), .bus_oe(),
	.d_o(cpu_d_o), .d_oe(), .d_i(cpu_d_i),
	.dsack0_n(dsack0_n), .dsack1_n(dsack1_n), .sterm_n(1'b1),
	.berr_n(cpu_berr_n), .halt_n(1'b1), .avec_n(1'b1), .ciin_n(cpu_ciin_n),
	.cback_n(1'b1), .br_n(1'b1), .bg_n(), .bgack_n(1'b1),
	.ipl_n(ipl_n), .ipend_n(),
	.reset_n_i(reset_n), .reset_n_oe(cpu_rst_oe),
	.cdis_n(1'b1), .mmudis_n(1'b1), .refill_n(), .status_n(),
	.fast_req(fast_req), .fast_addr(fast_addr), .fast_fc(fast_fc), .fast_rw(fast_rw),
	.fast_ci(), .fast_burst(fast_burst), .fast_be(fast_be), .fast_wdata(fast_wdata),
	.fast_match(fast_match), .fast_locked(fast_xmem), .fast_ready(p_ready),
	.fast_valid(p_valid), .fast_last(p_last), .fast_word(p_word), .fast_rdata(p_rdata),
	.dbg_pc(dbg_pc), .dbg_sr(), .dbg_state(), .dbg_inst(),
	.tm_pop(), .tm_md(), .tm_ir(), .tm_q(), .tm_qn(), .tm_scan(), .tm_flush(),
	.fetch_stop_v(1'b0), .fetch_stop(32'd0), .fetch_scan_v(1'b0), .fetch_scan_to(32'd0),
	.dbg_halted(dbg_halted), .dbg_vbr(dbg_vbr), .dbg_cacr(dbg_cacr), .dbg_cache_clear(),
	.snoop_we(snp_we), .snoop_addr({8'h00, snp_a}),
	.nmi_vec_nocache(1'b0), .fetch_lazy(1'b0)
);

assign reset_out_n = ~cpu_rst_oe;

//---------------------------------------------------------------------------
// cycle decode
//---------------------------------------------------------------------------
wire c_start   = ~cpu_as_n & (cpu_rw | ~cpu_ds_n);   // writes: data valid with DS
wire c_cpusp   = (cpu_fc == 3'b111);
wire c_iack    = c_cpusp & (cpu_a[19:16] == 4'hF);
wire c_high    = (cpu_a[31:24] != 8'h00);
wire c_ci      = (cpu_a[23:22] == 2'b11) & (cpu_a[23:20] != 4'hF);   // $C00000-$EFFFFF
wire c_uds     = ~cpu_a[0];                             // 16-bit port byte enables
wire c_lds     =  cpu_a[0] | (cpu_siz != 2'b01);
wire can_start = ~sys_ce & ~dma_busy;

// IPL ROM mapped at $000000 (X68mmapCV's IPLen, reset by srstn = CPU reset or
// RESET instruction): cleared by a bus cycle with A23 set at sys_ce
reg  ovl = 1'b1;
always @(posedge clk)
	if (~reset_n | cpu_rst_oe) ovl <= 1'b1;
	else if (sys_ce & ~as_n & eab[23]) ovl <= 1'b0;

assign fast_match = (FAST != 0) && !ovl && (fast_fc != 3'b111) &&
                    (fast_xmem ||
                     (HIGH_BERR == 0 || fast_addr[31:24] == 8'h00) &&
                     (fast_addr[23:22] != 2'b11 ||                       // main RAM
                      (fast_addr[23:20] == 4'hF && fast_rw)));           // ROM, reads
assign fast_ready = (st == S_FRDY);

// What the states below serve: the native port itself, or what x68030_l2
// passes on of it.  A write that x68030_l2 has answered is still to be done
// here, so there its requests go before the processor's X68000 bus cycles.
wire        m_req, m_rw, m_burst, m_ce;
wire        m_wq;                              // x68030_l2 holds writes for here
wire [23:0] m_addr;
wire  [3:0] m_be;
wire [31:0] m_wdata;
wire        l2_on;                             // x68030_l2 is in the path
generate if (L2 != 0 || L2OPT != 0) begin : g_l2
	reg l_we;                                  // the processor's own bus writes, once each
	// above 16 MB the requests go to x68030_xmem; there is one at a time, and
	// d_addr stays until the next
	wire        d_req, x_ready, x_valid, x_last;
	wire [26:0] d_addr;
	wire  [1:0] x_word;
	wire [31:0] x_rdata;
	wire        d_x = (XMEM != 0) & (d_addr[26:24] != 3'd0);
	// what x68030_l2 answers and asks, and past it when it is out of the path
	wire        c_ready, c_valid, c_last, c_rw, c_burst, c_ce, c_wq, c_idle;
	wire  [1:0] c_word;
	wire [31:0] c_rdata, c_wdata;
	wire  [3:0] c_be;
	assign m_req   = l2_on ? d_req & ~d_x : fast_req;
	assign m_addr  = l2_on ? d_addr[23:0] : fast_addr[23:0];
	assign m_rw    = l2_on ? c_rw    : fast_rw;
	assign m_burst = l2_on ? c_burst : fast_burst;
	assign m_be    = l2_on ? c_be    : fast_be;
	assign m_wdata = l2_on ? c_wdata : fast_wdata;
	assign m_ce    = l2_on ? c_ce    : cpu_ce;
	assign m_wq    = l2_on & c_wq;
	assign p_ready = l2_on ? c_ready : fast_ready;
	assign p_valid = l2_on ? c_valid : fvalid;
	assign p_last  = l2_on ? c_last  : flast;
	assign p_word  = l2_on ? c_word  : fword;
	assign p_rdata = l2_on ? c_rdata : frdata;
	if (L2OPT != 0) begin : g_opt
		// It comes and goes between two requests, with nothing under way.  Out of
		// the path it is held in reset, so it is empty when it comes back; it is
		// write-through, so nothing is lost when it goes.
		reg on = 1'b0;
		wire quiet = ~fast_req & (st == S_IDLE) & ~fvalid & (~on | c_idle);
		always @(posedge clk)
			if (~reset_n | quiet) on <= l2_en;
		assign l2_on = on;
	end else begin : g_all
		assign l2_on = 1'b1;
	end
	if (XMEM != 0) begin : g_x
		x68030_xmem xmem (
			.clk(clk), .reset_n(reset_n),
			.req(d_req & d_x), .rw(m_rw), .burst(m_burst), .addr(d_addr), .be(m_be), .wdata(m_wdata), .ce(m_ce),
			.ready(x_ready), .valid(x_valid), .last(x_last), .word(x_word), .rdata(x_rdata),
			.x_rd(xm_rd), .x_we(xm_we), .x_addr(xm_addr), .x_din(xm_din), .x_be(xm_be), .x_dout(xm_dout), .x_done(xm_done)
		);
	end else begin : g_nx
		assign {x_ready, x_valid, x_last, x_word, x_rdata} = 37'd0;
		assign xm_rd = 1'b0; assign xm_we = 1'b0; assign xm_addr = 29'd0; assign xm_din = 64'd0; assign xm_be = 8'd0;
	end
	always @(posedge clk) l_we <= ~as_n & ~rw_n;
	x68030_l2 #(.SB(L2SB)) l2 (
		.clk(clk), .reset_n(reset_n & l2_on), .cpu_ce(cpu_ce),
		.u_req(fast_req & l2_on), .u_rw(fast_rw), .u_burst(fast_burst), .u_addr({fast_xmem ? fast_addr[26:24] : 3'd0, fast_addr[23:0]}),
		.u_be(fast_be), .u_wdata(fast_wdata), .u_ready(c_ready),
		.u_valid(c_valid), .u_last(c_last), .u_word(c_word), .u_rdata(c_rdata),
		.d_req(d_req), .d_rw(c_rw), .d_burst(c_burst), .d_addr(d_addr), .d_be(c_be), .d_wdata(c_wdata),
		.d_ce(c_ce), .d_wq(c_wq), .idle(c_idle), .d_ready(d_x ? x_ready : fast_ready), .d_valid(d_x ? x_valid : fvalid), .d_last(d_x ? x_last : flast),
		.d_word(d_x ? x_word : fword), .d_rdata(d_x ? x_rdata : frdata),
		.inv_a(snp_we), .inv_a_addr(snp_a[23:4]),
		.inv_b(~as_n & ~rw_n & ~l_we), .inv_b_addr(eab[23:4])
	);
end else begin : g_no_l2
	assign l2_on = 1'b0;
	assign m_req = fast_req;   assign m_rw = fast_rw;       assign m_burst = fast_burst;
	assign m_addr = fast_addr[23:0]; assign m_be = fast_be; assign m_wdata = fast_wdata;
	assign m_ce = cpu_ce;      assign m_wq = 1'b0;
	assign xm_rd = 1'b0; assign xm_we = 1'b0; assign xm_addr = 29'd0; assign xm_din = 64'd0; assign xm_be = 8'd0;
	assign p_ready = fast_ready; assign p_valid = fvalid;   assign p_last = flast;
	assign p_word = fword;       assign p_rdata = frdata;
end endgenerate

// FAST request, as taken
reg  [23:4] f_line;
reg   [1:0] f_lw;          // longword in the line
reg   [1:0] f_n;           // beats left after this one
reg         f_half;        // 0: the high word (A1 = 0), 1: the low word
reg   [3:0] f_be;
reg  [31:0] f_wd;
reg  [15:0] f_hi;
reg         f_age;         // the address has been on the port for a clock edge
reg         f_cep;         // the clock after a sys_ce clock

localparam S_IDLE  = 4'd0,   // waiting for a processor cycle
           S_XFER  = 4'd1,   // X68000 cycle open, waiting for DTACK/BERR
           S_LATCH = 4'd2,   // DTACK seen: latch data, close the X68000 cycle
           S_ACK   = 4'd3,   // DSACK to the processor until it negates AS
           S_BERR  = 4'd4,   // BERR to the processor until it negates AS
           S_REC   = 4'd5,   // AS negated until a sys_ce has seen it
           S_IARM  = 4'd6,   // IACK: FC = 7 until a sys_ce arms INTcont
           S_IRDW  = 4'd7,   // IACK: wait to start a vector table read
           S_IRD   = 4'd8,   // IACK: vector table read open
           S_IREC  = 4'd9,   // IACK: AS negated until a sys_ce has seen it
           S_ICLR  = 4'd10,  // IACK: a neutral address until INTcont disarms
           S_IRESP = 4'd11,  // IACK: vector number to the processor
           S_FRDY  = 4'd12,  // FAST: port held, fast_ready until a processor clock takes it
           S_FRD   = 4'd13,  // FAST: reading words
           S_FWR   = 4'd14,  // FAST: writing words
           S_FREC  = 4'd15;  // FAST: port given back; cpu_idle until a sys_ce, last beat taken

reg [3:0] st = S_IDLE;
reg [2:0] ilvl;
reg [1:0] irn;               // 0, 1: vector table words; 2, 3: dummy reads
reg [7:0] ivec;
reg       idle_r = 1'b1;

assign cpu_idle = idle_r;

always @(posedge clk) begin
	if (~reset_n) begin
		st <= S_IDLE;
		as_n <= 1'b1; uds_n <= 1'b1; lds_n <= 1'b1; rw_n <= 1'b1;
		fc <= 3'b110; eab <= 23'd0; dout <= 16'd0;
		dsack0_n <= 1'b1; dsack1_n <= 1'b1; cpu_berr_n <= 1'b1; cpu_ciin_n <= 1'b1;
		cpu_d_i <= 32'd0;
		idle_r <= 1'b1;
		fr_act <= 1'b0; fr_rd <= 1'b0; fr_wr <= 2'b00;
		fvalid <= 1'b0; flast <= 1'b0;
	end else begin
		idle_r <= 1'b0;
		f_cep  <= sys_ce;
		f_age  <= 1'b1;
		if (fvalid & m_ce) begin fvalid <= 1'b0; flast <= 1'b0; end     // beat taken
		case (st)
		S_IDLE: begin
			idle_r <= 1'b1;
			if (c_start && !(l2_on && (m_req || m_wq))) begin
				if (c_iack) begin
					if (can_start) begin
						idle_r <= 1'b0;
						ilvl <= cpu_a[3:1];
						fc <= 3'b111; rw_n <= 1'b1;
						st <= S_IARM;
					end
				end else if (c_cpusp || (HIGH_BERR && c_high)) begin
					cpu_berr_n <= 1'b0;
					st <= S_BERR;
				end else if (can_start) begin
					idle_r <= 1'b0;
					eab   <= cpu_a[23:1];
					fc    <= cpu_fc;
					rw_n  <= cpu_rw;
					dout  <= cpu_d_o[31:16];
					as_n  <= 1'b0;
					uds_n <= ~c_uds;
					lds_n <= ~c_lds;
					cpu_ciin_n <= ~c_ci;
					st <= S_XFER;
				end
			end else if (FAST != 0 && m_req && can_start) begin
				idle_r <= 1'b0;
				fr_act <= 1'b1;
				st <= S_FRDY;
			end
		end

		// ---- FAST: native port requests -------------------------------
		S_FRDY: begin
			if (~m_req) begin
				fr_act <= 1'b0;                          // withdrawn (not expected)
				st <= S_FREC;
			end else if (m_ce) begin                   // taken at this edge
				f_line <= m_addr[23:4];
				f_lw   <= m_addr[3:2];
				f_n    <= m_burst ? 2'd3 : 2'd0;
				f_be   <= m_be;
				f_wd   <= m_wdata;
				f_age  <= 1'b0;
				f_cep  <= 1'b0;
				if (m_rw) begin
					fr_addr <= {m_addr[23:2], 1'b0};
					fr_rd   <= 1'b1;
					f_half  <= 1'b0;
					st <= S_FRD;
				end else begin
					// the first word with a byte to write
					f_half  <= ~|m_be[3:2];
					fr_addr <= {m_addr[23:2], ~|m_be[3:2]};
					fr_wdat <= |m_be[3:2] ? m_wdata[31:16] : m_wdata[15:0];
					fr_wr   <= |m_be[3:2] ? m_be[3:2] : m_be[1:0];
					st <= S_FWR;
				end
			end
		end

		S_FRD: begin
			if (f_age && fr_ack) begin
				if (~f_half) begin
					f_hi    <= fr_rdat;
					f_half  <= 1'b1;
					fr_addr[1] <= 1'b1;
					f_age   <= 1'b0;
				end else if (~fvalid | m_ce) begin     // the last beat is (being) taken
					frdata <= {f_hi, fr_rdat};
					fword  <= f_lw;
					fvalid <= 1'b1;
					flast  <= (f_n == 2'd0);
					if (f_n == 2'd0) begin
						fr_rd  <= 1'b0;
						fr_act <= 1'b0;
						st <= S_FREC;
					end else begin
						f_n    <= f_n - 2'd1;
						f_lw   <= f_lw + 2'd1;           // wraps in the line
						f_half <= 1'b0;
						fr_addr <= {f_line, f_lw + 2'd1, 1'b0};
						f_age  <= 1'b0;
					end
				end
			end
		end

		S_FWR: begin
			if (f_cep && fr_ack) begin                   // taken at the last sys_ce
				if (~f_half && |f_be[1:0]) begin
					f_half  <= 1'b1;
					fr_addr[1] <= 1'b1;
					fr_wdat <= f_wd[15:0];
					fr_wr   <= f_be[1:0];
					f_cep   <= 1'b0;
				end else begin
					fr_wr  <= 2'b00;
					fr_act <= 1'b0;
					fvalid <= 1'b1;                      // no beat is pending on a write
					flast  <= 1'b1;
					fword  <= f_lw;
					st <= S_FREC;
				end
			end
		end

		S_FREC: begin
			idle_r <= 1'b1;
			if (sys_ce & idle_r & ~fvalid) st <= S_IDLE;
		end

		S_XFER: begin
			if (~berr_n) begin
				as_n <= 1'b1; uds_n <= 1'b1; lds_n <= 1'b1;
				cpu_berr_n <= 1'b0;
				st <= S_BERR;
			end else if (~dtack_n) begin
				st <= S_LATCH;
			end
		end

		S_LATCH: begin
			cpu_d_i <= {din, din};
			as_n <= 1'b1; uds_n <= 1'b1; lds_n <= 1'b1;
			dsack1_n <= 1'b0;
			st <= S_ACK;
		end

		S_ACK: begin
			if (cpu_as_n) begin
				dsack0_n <= 1'b1; dsack1_n <= 1'b1; cpu_ciin_n <= 1'b1;
				st <= S_REC;
			end
		end

		S_BERR: begin
			if (cpu_as_n) begin
				cpu_berr_n <= 1'b1;
				st <= S_REC;
			end
		end

		S_REC: begin
			if (sys_ce) st <= S_IDLE;
		end

		// ---- interrupt acknowledge --------------------------------------
		S_IARM: begin
			if (sys_ce) begin
				// INTcont is armed at this edge; the reads must not carry FC = 7
				fc  <= 3'b101;
				eab <= {17'h00000, 2'b11, ilvl, 1'b0};   // $60 + 4 * level (A23-A1)
				irn <= 2'd0;
				st  <= S_IRDW;
			end
		end

		S_IRDW: begin
			if (can_start) begin
				as_n <= 1'b0; uds_n <= 1'b0; lds_n <= 1'b0; rw_n <= 1'b1;
				st <= S_IRD;
			end
		end

		S_IRD: begin
			if (~dtack_n || ~berr_n) begin
				if (irn == 2'd0) ivec <= ~berr_n ? 8'h18 : vec_addr[9:2];   // spurious on BERR
				as_n <= 1'b1; uds_n <= 1'b1; lds_n <= 1'b1;
				st <= S_IREC;
			end
		end

		S_IREC: begin
			if (sys_ce) begin
				irn <= irn + 2'd1;
				if (irn == 2'd0)
					eab[1] <= 1'b1;                      // second word of the entry
				else
					eab <= 23'd0;                        // outside $60-$7F: disarms INTcont
				st <= (irn == 2'd3) ? S_ICLR : S_IRDW;
			end
		end

		S_ICLR: begin
			if (sys_ce) begin
				cpu_d_i  <= {4{ivec}};
				dsack0_n <= 1'b0;                        // 8-bit port: vector on D31-D24
				st <= S_IRESP;
			end
		end

		S_IRESP: begin
			if (cpu_as_n) begin
				dsack0_n <= 1'b1;
				st <= S_IDLE;
			end
		end

		default: st <= S_IDLE;
		endcase
	end
end

endmodule
