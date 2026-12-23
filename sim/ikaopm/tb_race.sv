// SPDX-License-Identifier: GPL-3.0-or-later
// Both FM cores behind the core's OPM wait (X68K_top's opm_wstate): an address
// write and a data write to the timer B register with a gap of 1 to 40 sysclk
// (25 ns) between them, at 60 phases each, with and without a status read in
// between as music drivers do. Every write must reach the register.
`timescale 1ns/1ps
module tb;
	logic clk = 0; always #12.5 clk = ~clk;
	logic rstn = 0; int n10 = 0; logic [1:0] ce = 0; int n20 = 0;
	always @(posedge clk) begin n10 <= n10 == 9 ? 0 : n10 + 1; n20 <= n20 == 19 ? 0 : n20 + 1; ce[0] <= n10 == 9; ce[1] <= n20 == 19; end
	logic csn = 1, wrn = 1, rdn = 1, a0 = 0; logic [7:0] d = 0; logic [1:0] ws = 0;
	always @(posedge clk) if (!rstn || csn || (wrn && rdn)) ws <= 0; else if (ce[0] && ws != 3) ws <= ws + 1;
	wire iowait = !csn && (!wrn || !rdn) && ws != 3;
	wire [7:0] odk, odj;
	IKAOPM #(.FULLY_SYNCHRONOUS(1), .FAST_RESET(1), .USE_BRAM(0)) ika (.i_EMUCLK(clk), .i_phiM_PCEN_n(~ce[0]), .i_IC_n(rstn), .i_CS_n(csn), .i_RD_n(rdn), .i_WR_n(wrn), .i_A0(a0), .i_D(d), .o_D(odk), .o_D_OE(),
		.o_CT1(), .o_CT2(), .o_IRQ_n(), .o_SH1(), .o_SH2(), .o_SO(), .o_EMU_R_SAMPLE(), .o_EMU_L_SAMPLE(), .o_EMU_R_EX(), .o_EMU_L_EX(), .o_EMU_R(), .o_EMU_L(), .o_phi1());
	wire jct1, jct2;
	jt51 jt (.rst(~rstn), .clk(clk), .cen(ce[0]), .cen_p1(ce[1]), .cs_n(csn), .wr_n(wrn), .a0(a0), .din(d), .dout(odj), .ct1(jct1), .ct2(jct2), .irq_n(), .sample(), .left(), .right(), .xleft(), .xright());
	task automatic acc(input logic w, input logic a, input logic [7:0] v, input int gap);
		csn <= 0; a0 <= a; d <= v; if (w) wrn <= 0; else rdn <= 0;
		do @(posedge clk); while (iowait); repeat (2) @(posedge clk);          // DTACK to the strobes' end
		csn <= 1; wrn <= 1; rdn <= 1; d <= 8'h00; repeat (gap) @(posedge clk);
	endtask
	int bad_i, bad_j, n, bad = 0; logic [7:0] v;
	initial begin
		repeat (400) @(posedge clk); rstn = 1; repeat (4000) @(posedge clk);
		for (int poll = 0; poll < 2; poll++) for (int gap = 1; gap <= 40; gap = gap < 8 ? gap + 1 : gap + 4) begin
			bad_i = 0; bad_j = 0; n = 0;
			for (int ph = 0; ph < 60; ph++) begin
				repeat (ph + 800) @(posedge clk);                                  // not busy
				v = 8'(ph * 37 + gap * 11 + 5);
				acc(1, 0, 8'h12, gap); if (poll) acc(0, 1, 0, gap); acc(1, 1, v, 5);  // timer B register
				repeat (200) @(posedge clk); n++;
				if (ika.clkb !== v) bad_i++;
				if (jt.u_mmr.value_B !== v) bad_j++;
			end
			$display("%s gap %0d sysclk (%0.0f ns): IKAOPM %0d of %0d writes lost, JT51 %0d", poll ? "status read between," : "address then data,   ", gap, gap * 25.0, bad_i, n, bad_j);
			bad += bad_i + bad_j;
		end
		$display("%s", bad == 0 ? "PASS" : "FAIL");
		$finish;
	end
endmodule
