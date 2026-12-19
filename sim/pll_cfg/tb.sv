`timescale 1 ps / 1 ps
// SPDX-License-Identifier: GPL-3.0-or-later
// x68k_video_clock with the full PLL writer (pll_cfg) against the cut-down
// one (pll_cfg_c, LEAN_CFG=1): same mode requests, each with its own PLL
// model; reconfig_to_pll, ready and active_mode must be equal at every clock.
module tb;
	reg clk = 0;
	always #5000 clk = ~clk;
	reg reset_n = 0;
	reg [3:0] mode = 4'd0;
	reg v60 = 0;
	wire rdy0, rdy1;
	wire [3:0] am0, am1;
	wire ck0, ck1;
	x68k_video_clock #(.LEAN_CFG(0)) u0 (.refclk(clk), .mgmt_clk(clk), .reset_n(reset_n), .mode(mode), .v60(v60), .clk_video(ck0), .ready(rdy0), .active_mode(am0));
	x68k_video_clock #(.LEAN_CFG(1)) u1 (.refclk(clk), .mgmt_clk(clk), .reset_n(reset_n), .mode(mode), .v60(v60), .clk_video(ck1), .ready(rdy1), .active_mode(am1));

	integer cyc = 0, errors = 0, writes = 0, reads = 0, changes = 0, readys = 0, seed;
	reg [31:0] r;
	always @(posedge clk) begin
		cyc <= cyc + 1;
		if (u0.to_pll !== u1.to_pll || rdy0 !== rdy1 || am0 !== am1 || u0.waitrequest !== u1.waitrequest) begin
			if (errors < 10) $display("MISMATCH at %0d: to_pll %h / %h  wait %b/%b  ready %b/%b  mode %h/%h",
				cyc, u0.to_pll, u1.to_pll, u0.waitrequest, u1.waitrequest, rdy0, rdy1, am0, am1);
			errors = errors + 1;
		end
		if (u0.to_pll[2] && u0.to_pll[1]) writes = writes + 1;
		if (u0.to_pll[3]) reads = reads + 1;
		if (rdy0 && !u0.ready) ;
	end
	reg lrdy = 0;
	always @(posedge clk) begin lrdy <= rdy0; if (rdy0 && !lrdy) readys = readys + 1; end

	initial begin
		if (!$value$plusargs("seed=%d", seed)) seed = 1;
		r = $random(seed);
		repeat (20) @(posedge clk);
		reset_n = 1;
		repeat (400) begin
			// hold a mode for a while (often long enough to finish a reconfiguration, sometimes not)
			r = $random(seed);
			repeat ((r[3] ? 3000 : 40) + r[11:4]) @(posedge clk);
			r = $random(seed);
			mode = r[3:0]; v60 = r[4];
			changes = changes + 1;
			if (r[9:5] == 0) begin reset_n = 0; repeat (5) @(posedge clk); reset_n = 1; end
		end
		repeat (5000) @(posedge clk);
		$display("%s: %0d clocks, %0d mode requests, %0d DPRIO writes, %0d reads, ready %0d times, errors %0d",
			errors ? "FAIL" : "PASS", cyc, changes, writes, reads, readys, errors);
		$finish;
	end
endmodule
