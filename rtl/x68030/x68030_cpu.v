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
//   (they acknowledge the device as before), takes the vector number from //
//   the address INTcont puts on the bus, and returns it as an 8-bit port.  //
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
//--------------------------------------------------------------------------//

module x68030_cpu
#(
	parameter HIGH_BERR = 0,   // 1: A31-A24 != 0 is a bus error, 0: ignored (X68030)
	parameter COPRO = 0        // 1: the AP68030's coprocessor interface (no coprocessor
	                           // is on this bus: every CpID 1-7 access is a bus error)
)
(
	input             clk,         // sysclk (40 MHz)
	input             sys_ce,      // X68000 bus tick (one clock in four)
	input       [1:0] speed,       // 0: 10 MHz, 1: 20 MHz, 2: 25 MHz, 3: 40 MHz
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

ap030_top #(.USE_CE(1), .EC030(1), .COPRO(COPRO)) cpu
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
	.fast_req(), .fast_addr(), .fast_fc(), .fast_rw(), .fast_ci(), .fast_burst(),
	.fast_be(), .fast_wdata(), .fast_match(1'b0), .fast_ready(1'b0),
	.fast_valid(1'b0), .fast_last(1'b0), .fast_word(2'd0), .fast_rdata(32'd0),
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
           S_IRESP = 4'd11;  // IACK: vector number to the processor

reg [3:0] st = S_IDLE;
reg [2:0] ilvl;
reg       irn;               // second vector table read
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
	end else begin
		idle_r <= 1'b0;
		case (st)
		S_IDLE: begin
			idle_r <= 1'b1;
			if (c_start) begin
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
			end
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
				irn <= 1'b0;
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
				if (~irn) ivec <= ~berr_n ? 8'h18 : vec_addr[9:2];   // spurious on BERR
				as_n <= 1'b1; uds_n <= 1'b1; lds_n <= 1'b1;
				st <= S_IREC;
			end
		end

		S_IREC: begin
			if (sys_ce) begin
				if (~irn) begin
					irn <= 1'b1;
					eab[1] <= 1'b1;                      // second word of the entry
					st  <= S_IRDW;
				end else begin
					eab <= 23'd0;                        // outside $60-$7F: disarms INTcont
					st  <= S_ICLR;
				end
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
