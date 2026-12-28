// Testbench for x68030_cpu: the AP68030 bridge on a model of the X68000
// core's bus.  The glue between the processor and the bus is copied from
// X68K_top.vhd (mpu_as, mpu_rwn, the dbus mux, mpu_dtack, the BERR decode),
// INTcont is the core's own (VHDL converted with GHDL), and the DMAC model
// takes the bus with DMA63450's rule plus the new cpu_idle input.
`timescale 1ns/1ps

module tb;
parameter MMU = 0;     // the bridge's: 1 is the X68030MMU build
parameter COPRO = 0;   // the bridge's: run.sh builds both
parameter FAST = 0;    // the bridge's native port path (a model of memcont's CPU port below)
parameter L2 = 0;      // the bridge's: x68030_l2 in that path
parameter L2SB = 9;    // the bridge's: the second-level cache's size
parameter L2OPT = 0;   // the bridge's: the second-level cache comes and goes with l2_en (+l2sw: 0 off, 1 on, 2 at random)
parameter XMEM = 0;    // the bridge's: memory above 16 MB (a model of tvram_ddr's port below)

reg clk = 1'b0;
always #12.5 clk = ~clk;                       // 40 MHz

reg [1:0] div = 2'd0;
reg       sys_ce = 1'b0;
always @(posedge clk) begin div <= div + 2'd1; sys_ce <= &div; end

reg reset_n = 1'b0;
integer speed = 3;
// random, but the same at the same clock in every build, so that clocks compare
reg [31:0] tick = 0; always @(posedge clk) tick <= tick + 1;
function [31:0] rnd(input [31:0] k); reg [31:0] h; begin
	h = (tick + 32'h1234567) * 32'h9E3779B1 ^ k * 32'h85EBCA6B; h = (h ^ h >> 15) * 32'h2C1B3C6D; h = (h ^ h >> 12) * 32'h297A2D39; rnd = (h ^ h >> 15) >> 4; end endfunction
reg     l2_en = 0; integer l2sw = 0, l2n = 0, l2c = 0; reg l2o = 0;
always @(posedge clk) begin
	if (l2sw == 1) l2_en <= 1; else if (l2sw == 2 && rnd(1) % 700 == 0) l2_en <= ~l2_en;
	l2o <= dut.l2_on; if (l2o != dut.l2_on) l2n = l2n + 1; if (dut.l2_on) l2c = l2c + 1;
end
integer cycles = 0;
integer limit = 4000000;
reg [8*256-1:0] hexfile;

//---------------------------------------------------------------------------
// the processor and its bridge
//---------------------------------------------------------------------------
wire        as_n, rw_n, uds_n, lds_n, cpu_idle, halted;
wire  [2:0] fc, ipl;
wire [23:1] eab;
wire [15:0] dout;
wire [15:0] dbus;
wire        mpu_dtack, mpu_berr_n;
wire [23:0] int_addr;
wire [31:0] pc;

reg         dma_own = 1'b0, dma_as = 1'b1, dma_rwn = 1'b1, dma_uds = 1'b1, dma_lds = 1'b1;
reg  [23:0] dma_addr = 24'd0;
reg  [15:0] dma_dout = 16'd0;

wire        fr_act, fr_rd;
wire [23:1] fr_addr;
wire  [1:0] fr_wr;
wire [15:0] fr_wdat;
reg  [15:0] fr_rdat = 16'd0;
wire        fr_ack;

x68030_cpu #(.MMU(MMU), .COPRO(COPRO), .FAST(FAST), .L2(L2), .L2SB(L2SB), .L2OPT(L2OPT), .XMEM(XMEM)) dut
(
	.clk(clk), .sys_ce(sys_ce), .speed(speed[1:0]), .l2_en(l2_en), .reset_n(reset_n), .reset_out_n(),
	.as_n(as_n), .rw_n(rw_n), .uds_n(uds_n), .lds_n(lds_n), .fc(fc), .eab(eab),
	.dout(dout), .din(dbus), .dtack_n(mpu_dtack), .berr_n(mpu_berr_n), .ipl_n(ipl),
	.dma_busy(dma_own), .cpu_idle(cpu_idle), .vec_addr(int_addr),
`ifdef NO_SNOOP
	.dma_wr(1'b0), .dma_addr(dma_addr),
`else
	.dma_wr(dma_own & ~dma_as & ~dma_rwn), .dma_addr(dma_addr),
`endif
	.fr_act(fr_act), .fr_addr(fr_addr), .fr_rd(fr_rd), .fr_wr(fr_wr), .fr_wdat(fr_wdat),
	.fr_rdat(fr_rdat), .fr_ack(fr_ack),
	.xm_rd(xm_rd), .xm_we(xm_we), .xm_addr(xm_addr), .xm_din(xm_din), .xm_be(xm_be), .xm_dout(xm_dout), .xm_done(xm_done),
	.dbg_pc(pc), .dbg_vbr(), .dbg_cacr(), .dbg_halted(halted)
);

// XMEM: tvram_ddr's client port with 1 MB of DDR3 behind it, the address
// bits above that folded in so that a wrong one shows
reg  [63:0] ddr [0:131071];
wire        xm_rd, xm_we;
wire [28:0] xm_addr;
wire [63:0] xm_din;
wire  [7:0] xm_be;
reg [127:0] xm_dout = 128'd0;
reg         xm_done = 1'b0;
integer     xm_wait = 0, x_reads = 0, x_writes = 0;
wire [16:0] xi = xm_addr[16:0] ^ {xm_addr[23:17], 10'd0};
always @(posedge clk) begin
	if (!xm_rd && !xm_we) begin xm_done <= 1'b0; xm_wait <= 5 + rnd(2) % 20; end
	else if (!xm_done) begin
		if (xm_wait != 0) xm_wait <= xm_wait - 1;
		else begin
			xm_done <= 1'b1;
			if (xm_addr[28:24] != 5'b00110 || (xm_rd && xm_we) || (xm_rd && xm_addr[0]) || xm_addr[23:21] == 3'd0) begin
				$display("ERROR: DDR3 request rd %0d we %0d at %08x", xm_rd, xm_we, {xm_addr, 3'd0}); errors = errors + 1;
			end
			if (xm_rd) begin xm_dout <= {ddr[xi | 17'd1], ddr[xi]}; x_reads = x_reads + 1; end
			else begin
				for (integer k = 0; k < 8; k = k + 1) if (xm_be[k]) ddr[xi][8*k +: 8] <= xm_din[8*k +: 8];
				x_writes = x_writes + 1;
			end
		end
	end
end

// X68K_top.vhd glue
wire [23:0] mpu_addr = {eab, ~lds_n & uds_n};
wire        mpu_rwn  = as_n | rw_n | (lds_n & uds_n);
wire        mpu_as   = rw_n ? as_n : mpu_rwn;

//---------------------------------------------------------------------------
// INTcont, level 6 device (MFP-like, vector $4C, level-sensitive)
//---------------------------------------------------------------------------
reg  irq6 = 1'b0;
wire iack6;
INTcont intc
(
	.int7(1'b0), .vect7(8'h1f), .e_ln7(1'b1),
	.int6(irq6), .vect6(8'h4c), .e_ln6(1'b0),
	.int5(1'b0), .vect5(8'h1d), .e_ln5(1'b0),
	.int4(1'b0), .vect4(8'h1c), .e_ln4(1'b0),
	.int3(1'b0), .vect3(8'h1b), .e_ln3(1'b0),
	.int2(1'b0), .vect2(8'h1a), .e_ln2(1'b1),
	.int1(1'b0), .vect1(8'h19), .e_ln1(1'b1),
	.fc(fc), .addrin(mpu_addr), .rw(mpu_rwn), .dtack(mpu_dtack),
	.clk(clk), .ce(sys_ce), .rstn(reset_n),
	.iack7(), .ivack7(), .iack6(iack6), .ivack6(), .iack5(), .ivack5(), .iack4(), .ivack4(),
	.iack3(), .ivack3(), .iack2(), .ivack2(), .iack1(), .ivack1(),
	.IPL(ipl), .addrout(int_addr)
);

//---------------------------------------------------------------------------
// shared bus
//---------------------------------------------------------------------------
wire [23:0] abus   = dma_own ? dma_addr : int_addr;
wire        b_as   = dma_own ? dma_as   : mpu_as;
wire        b_udsn = dma_own ? dma_uds  : uds_n;
wire        b_ldsn = dma_own ? dma_lds  : lds_n;
wire        b_rwn  = dma_own ? dma_rwn  : mpu_rwn;

reg  [15:0] ram  [0:524287];                   // $000000-$0FFFFF
reg  [15:0] vram [0:32767];                    // $C00000-$C0FFFF (cache inhibited)
wire sel_ram  = (abus[23:20] == 4'h0);
wire sel_vram = (abus[23:16] == 8'hC0);
wire sel_tb   = (abus[23:8]  == 16'hE8F0);
wire sel_berr = (abus[23:10] == {12'he9e, 2'b00});

reg  [15:0] counter = 16'd0;
wire [15:0] m_odat = sel_ram  ? ram[abus[19:1]] :
                     sel_vram ? vram[abus[15:1]] :
                     (sel_tb && abus[7:0] == 8'h04) ? counter : 16'h0000;

assign dbus = (dma_own && !dma_rwn) ? dma_dout :
              (!rw_n && !dma_own)   ? dout :
              m_odat;

reg  ack_n = 1'b1, acked = 1'b0;
reg  [1:0] lat = 2'd0;
assign mpu_dtack  = dma_own ? 1'b1 : ack_n;
assign mpu_berr_n = (!b_as && !dma_own && sel_berr) ? 1'b0 : 1'b1;

reg  [15:0] res_hi;
reg         dma_req = 1'b0;
reg  [19:0] dma_delay = 20'd0;
always @(posedge clk) if (dma_delay != 20'd0) begin
	if (dma_delay == 20'd1) dma_req <= 1'b1;
	dma_delay <= dma_delay - 20'd1;
end
integer     errors = 0;
integer     phase = 0;
reg         trace = 1'b0;
reg         las_n = 1'b1;
always @(posedge clk) begin
	las_n <= as_n;
	if (trace && las_n && !as_n && phase >= 6)
		$display("  cyc %0d: %s %06x fc%0d dma_req %0d own %0d", cycles, rw_n ? "R" : "W", mpu_addr, fc, dma_req, dma_own);
end

task automatic wr(input [23:0] a, input [15:0] d, input u, input l);
	if (a[23:20] == 4'h0) begin
		if (u) ram[a[19:1]][15:8] = d[15:8];
		if (l) ram[a[19:1]][7:0]  = d[7:0];
	end else if (a[23:16] == 8'hC0) begin
		if (u) vram[a[15:1]][15:8] = d[15:8];
		if (l) vram[a[15:1]][7:0]  = d[7:0];
	end
endtask

always @(posedge clk) if (sys_ce) begin
	if (!b_as && (!b_udsn || !b_ldsn) && !acked && !(sel_berr && !dma_own)) begin
		if (lat == 2'd0) begin
			ack_n <= 1'b0; acked <= 1'b1;
			if (!b_rwn) begin
				wr(abus, dbus, !b_udsn, !b_ldsn);
				if (sel_tb && !dma_own) begin
					case (abus[7:0])
					8'h00: res_hi = dbus;
					8'h02: begin
						$display("RESULT %08x at cycle %0d (speed %0d)", {res_hi, dbus}, cycles, speed);
						if ({res_hi, dbus} != 32'h1) errors = errors + 1;
						$finish;
					end
					8'h08: irq6 <= 1'b1;
					8'h0c: dma_delay <= {dbus, 4'h0};      // start after 16 * value clocks
					8'h10: begin $display("checkpoint %0d at cycle %0d", dbus, cycles); phase = dbus; end
					default: ;
					endcase
				end
			end else if (sel_tb && abus[7:0] == 8'h04 && !dma_own) begin
				counter <= counter + 16'd1;
			end
		end else
			lat <= lat - 2'd1;
	end
	if (b_as) begin ack_n <= 1'b1; acked <= 1'b0; lat <= rnd(3) % 3; end
end

always @(posedge clk) if (iack6) irq6 <= 1'b0;

//---------------------------------------------------------------------------
// memcont's CPU port as cachecont answers it, for the native port (FAST):
// four block-read cache blocks of 256 bytes, filled from the block start a
// word every one or two clocks after a random delay on a miss; a read is
// acked while its word is in the cache; a write while no block holding its
// address is being filled and a random write-cache busy is off, and it is
// taken at sys_ce.  ack = b_ack_q (backx at the last sys_ce) and backx.
// Read data: a RAM read on the clock edge.  Contents: the same ram[] as the
// X68000 bus model (the real cache keeps them coherent the same way).
//---------------------------------------------------------------------------
wire        mc_ram   = (fr_addr[23:20] == 4'h0);
reg  [23:8] blk_tag [0:3];
reg   [3:0] blk_val = 4'd0;
reg   [7:0] blk_fill [0:3];                    // words present: 0..blk_fill-1
reg   [1:0] blk_next = 2'd0;
reg         filling = 1'b0;
reg   [1:0] fill_b;
reg   [5:0] fill_wait;
reg         wbusy = 1'b0;
reg         back_q = 1'b0;
integer     f_reads = 0, f_writes = 0, f_bursts = 0, f_beats = 0;

function automatic [2:0] blk_of(input [23:1] a);   // {hit, block}
	integer k;
	blk_of = 3'b000;
	for (k = 0; k < 4; k = k + 1)
		if (blk_val[k] && blk_tag[k] == a[23:8]) blk_of = {1'b1, k[1:0]};
endfunction

wire  [2:0] mb = blk_of(fr_addr);
wire        mc_brack = fr_rd && mb[2] && ({1'b0, fr_addr[7:1]} < {1'b0, blk_fill[mb[1:0]]} || blk_fill[mb[1:0]] == 8'd128);
wire        mc_filling_here = filling && blk_tag[fill_b] == fr_addr[23:8] && blk_val[fill_b];
wire        mc_bwack = (fr_wr != 2'b00) && !mc_filling_here && !wbusy;
wire        mc_backx = mc_brack || mc_bwack;
assign      fr_ack = back_q && mc_backx;

always @(posedge clk) begin
	fr_rdat <= mc_ram ? ram[fr_addr[19:1]] : 16'h0000;
	if (sys_ce) begin
		back_q <= mc_backx;
		if (mc_bwack && mc_ram) begin
			if (fr_wr[1]) ram[fr_addr[19:1]][15:8] <= fr_wdat[15:8];
			if (fr_wr[0]) ram[fr_addr[19:1]][7:0]  <= fr_wdat[7:0];
		end
		if (rnd(4) % 4 == 0) wbusy <= ~wbusy;
	end
	// miss: allocate a block and fill it
	if (!filling && fr_rd && !mb[2]) begin
		filling <= 1'b1; fill_b <= blk_next; blk_next <= blk_next + 2'd1;
		blk_tag[blk_next] <= fr_addr[23:8]; blk_val[blk_next] <= 1'b1;
		blk_fill[blk_next] <= 8'd0; fill_wait <= 6'd4 + (rnd(5) % 24);
	end else if (filling) begin
		if (fill_wait != 6'd0) fill_wait <= fill_wait - 6'd1;
		else if (rnd(6) % 2) begin
			if (blk_fill[fill_b] == 8'd127) begin blk_fill[fill_b] <= 8'd128; filling <= 1'b0; end
			else blk_fill[fill_b] <= blk_fill[fill_b] + 8'd1;
		end
	end
end

// native port use, and its rules: the port only while the X68000 bus is idle
reg fr_rd_l = 1'b0, fr_act_l = 1'b0;
reg [2:0] ipl_l = 3'b111;
reg irq6_l = 1'b0;
always @(posedge clk) begin ipl_l <= ipl; irq6_l <= irq6; end
reg [1:0] fr_wr_l = 2'b00;
always @(posedge clk) begin
	fr_rd_l <= fr_rd; fr_wr_l <= fr_wr; fr_act_l <= fr_act;
	if (fr_act && !fr_act_l) begin
		if (dut.fast_rw) f_reads = f_reads + 1; else f_writes = f_writes + 1;
	end
	if (dut.st == 4'd12 && dut.m_ce && dut.m_req && dut.m_burst) f_bursts = f_bursts + 1;
	if (dut.fvalid && dut.m_ce) f_beats = f_beats + 1;
`ifdef FTRACE
	if (phase >= 5 && dut.st == 4'd12 && dut.cpu_ce && dut.fast_req)
		$display("  cyc %0d: native %s %08x be %b burst %0d wd %08x  pc %08x", cycles, dut.fast_rw ? "R" : "W",
		         dut.fast_addr, dut.fast_be, dut.fast_burst, dut.fast_wdata, pc);
	if (phase >= 5 && dut.fvalid && dut.cpu_ce)
		$display("  cyc %0d:   beat %0d %08x last %0d", cycles, dut.fword, dut.frdata, dut.flast);
	if (phase >= 5 && (ipl != ipl_l || irq6 != irq6_l || iack6))
		$display("  cyc %0d: ipl %b irq6 %0d iack6 %0d ackcount %0d", cycles, ipl, irq6, iack6, intc.ackcount);
	if (phase >= 5 && las_n && !as_n)
		$display("  cyc %0d: pins %s %06x fc%0d", cycles, rw_n ? "R" : "W", mpu_addr, fc);
`endif
	if (fr_act && (dma_own || !as_n)) begin
		$display("ERROR: native port held while the X68000 bus is in use (dma %0d as %0d), cycle %0d", dma_own, as_n, cycles);
		errors = errors + 1;
	end
	if (!fr_act && (fr_rd || fr_wr != 2'b00)) begin
		$display("ERROR: native port request without the port, cycle %0d", cycles);
		errors = errors + 1;
	end
	if (fr_act && (fr_rd || fr_wr != 2'b00) && !mc_ram && !(fr_rd && fr_addr[23:20] == 4'hF)) begin
		$display("ERROR: native port outside main RAM / ROM reads: %06x, cycle %0d", {fr_addr, 1'b0}, cycles);
		errors = errors + 1;
	end
end

//---------------------------------------------------------------------------
// DMAC model: takes the bus as DMA63450 does (at sys_ce, after AS rises, or
// when cpu_idle says the bus is free), writes four words, gives it back
//---------------------------------------------------------------------------
reg       lm_as = 1'b0;
`ifdef NO_IDLE
wire      buschk = (!lm_as && mpu_as);
`else
wire      buschk = (!lm_as && mpu_as) || cpu_idle;
`endif
reg [2:0] dst = 3'd0;
reg [4:0] di = 5'd0;
reg [1:0] dburst = 2'd0;
integer   dma_grants = 0, idle_grants = 0;
integer   dma_wait = 0, dma_wait_max = 0;     // clocks from a DMAC request to its grant
always @(posedge clk)
	if (dma_req && dst == 3'd0) begin
		dma_wait = dma_wait + 1;
		if (dma_wait > dma_wait_max) dma_wait_max = dma_wait;
	end else dma_wait = 0;

always @(posedge clk) if (sys_ce) begin
	lm_as <= mpu_as;
	case (dst)
	3'd0: if (dma_req && buschk) begin
		dma_own <= 1'b1; dst <= 3'd1; dma_grants = dma_grants + 1;
		if (!(!lm_as && mpu_as)) idle_grants = idle_grants + 1;
	end
	3'd1: begin
		dma_as <= 1'b0; dma_rwn <= 1'b0; dma_uds <= 1'b0; dma_lds <= 1'b0;
		dma_addr <= (di < 16) ? 24'h080000 + {di, 1'b0} : 24'h080100;
		dma_dout <= (di < 16) ? 16'h5A00 + di : 16'hAAAA;
		dst <= 3'd2;
	end
	3'd2: if (!ack_n) begin
		dma_as <= 1'b1; dma_rwn <= 1'b1; dma_uds <= 1'b1; dma_lds <= 1'b1;
		di <= di + 5'd1; dburst <= dburst + 2'd1;
		if (di == 5'd16) begin dst <= 3'd3; dma_req <= 1'b0; end
		else if (dburst == 2'd3) dst <= 3'd3;
		else dst <= 3'd1;
	end
	3'd3: begin dma_own <= 1'b0; dburst <= 2'd0; dst <= 3'd0; end
	default: dst <= 3'd0;
	endcase
end

//---------------------------------------------------------------------------
// checks
//---------------------------------------------------------------------------
always @(posedge clk) begin
	cycles <= cycles + 1;
	if (dma_own && !as_n) begin
		$display("ERROR: processor AS on the X68000 bus while the DMAC owns it, cycle %0d", cycles);
		errors = errors + 1;
	end
	if (halted) begin
		$display("ERROR: processor halted (double bus fault), PC %08x", pc);
		errors = errors + 1;
		$finish;
	end
	if (cycles == limit) begin
		$display("ERROR: timeout, PC %08x", pc);
		errors = errors + 1;
		$finish;
	end
end

final begin
	$display("DMAC grants %0d (on an idle bus %0d), longest wait %0d clocks, errors %0d", dma_grants, idle_grants, dma_wait_max, errors);
	if (XMEM) $display("memory above 16 MB: %0d lines read, %0d writes", x_reads, x_writes);
	if (L2OPT) $display("second-level cache: in the path for %0d of %0d clocks, %0d changes", l2c, cycles, l2n);
	if (FAST) $display("native port: %0d reads (%0d bursts), %0d writes, %0d beats", f_reads, f_bursts, f_writes, f_beats);
	if (dma_wait_max > 256) begin                // about 16 clocks when fair
		$display("ERROR: the DMAC waited %0d clocks for the bus", dma_wait_max);
		errors = errors + 1;
	end
	if (FAST && f_bursts == 0) begin
		$display("ERROR: no burst fill on the native port");
		errors = errors + 1;
	end
	if (errors == 0) $display("PASS"); else $display("FAIL");
end

initial begin
	integer i;
	for (i = 0; i < 524288; i = i + 1) ram[i] = 16'h0000;
	for (i = 0; i < 32768; i = i + 1) vram[i] = 16'h0000;
	if (!$value$plusargs("hex=%s", hexfile)) hexfile = "build/prog.hex";
	$readmemh(hexfile, ram);
	if ($value$plusargs("speed=%d", speed)) ;
	if ($value$plusargs("l2sw=%d", l2sw)) ;
	if ($value$plusargs("limit=%d", limit)) ;
	if ($test$plusargs("trace")) trace = 1'b1;
	repeat (40) @(posedge clk);
	reset_n = 1'b1;
end

endmodule
