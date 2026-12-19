`timescale 1 ps / 1 ps
// SPDX-License-Identifier: GPL-3.0-or-later
// Simulation models for sim/pll_cfg (not for synthesis).

// Cyclone V LUT: combout = lut_mask[{f,e,d,c,b,a}]
module cyclonev_lcell_comb #(
	parameter [63:0] lut_mask = 64'hAAAAAAAAAAAAAAAA,
	parameter dont_touch = "on"
) (
	input dataa, input datab, input datac, input datad, input datae, input dataf,
	output combout
);
	assign combout = lut_mask[{dataf, datae, datad, datac, datab, dataa}];
endmodule

// pll_native in place of rtl/VIDEO/pll_native.v: the fractional PLL's DPRIO
// port as a register file (64 x 16, byte enables, read data registered on
// the DPRIO clock), and lock lost for a while after any write. The two
// writers under test each get their own copy, so the copies stay equal only
// while the writers do.
module pll_native (
	input wire refclk,
	input wire rst,
	output wire outclk_0,
	output reg locked = 1'b0,
	input wire [63:0] reconfig_to_pll,
	output wire [63:0] reconfig_from_pll
);
	wire        dclk  = reconfig_to_pll[0];
	wire        drstn = reconfig_to_pll[1];
	wire        dwr   = reconfig_to_pll[2];
	wire        drd   = reconfig_to_pll[3];
	wire  [5:0] da    = reconfig_to_pll[9:4];
	wire [15:0] dwd   = reconfig_to_pll[25:10];
	wire  [1:0] dbe   = reconfig_to_pll[27:26];
	reg  [15:0] mem [0:63];
	reg  [15:0] rdata = 16'd0;
	reg  [11:0] lockcnt = 12'd200;
	integer i;
	initial for (i = 0; i < 64; i = i + 1) mem[i] = 16'h1234 ^ (16'h0101 * i[15:0]);
	always @(posedge dclk) begin
		if (dwr && drstn) begin
			if (dbe[0]) mem[da][7:0]  <= dwd[7:0];
			if (dbe[1]) mem[da][15:8] <= dwd[15:8];
		end
		if (drd) rdata <= mem[da];
		if (rst || (dwr && drstn)) begin locked <= 1'b0; lockcnt <= 12'd300; end
		else if (lockcnt != 0) lockcnt <= lockcnt - 1'b1;
		else locked <= 1'b1;
	end
	assign outclk_0 = refclk;
	assign reconfig_from_pll = {46'd0, 1'b1 /* phase_done */, locked, rdata};
endmodule

// altera_std_synchronizer: depth flip-flops in a row
module altera_std_synchronizer #(parameter depth = 3) (
	input clk, input reset_n, input din, output dout
);
	reg [depth-1:0] q = {depth{1'b0}};
	always @(posedge clk or negedge reset_n)
		if (!reset_n) q <= {depth{1'b0}};
		else q <= {q[depth-2:0], din};
	assign dout = q[depth-1];
endmodule
