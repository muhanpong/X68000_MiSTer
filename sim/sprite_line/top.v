// SPDX-License-Identifier: GPL-3.0-or-later
module top(input clk, rstn, input [23:0] addr, input wr, input [15:0] wdat, input [1:0] hres,
	input vres, vd1, field, hfreq, hcomp, vpstart, vblank, input [7:0] hvbgn, hvend, input [9:0] vvbgn, vvend,
	output [9:0] line_ref, line_new, line_bad, output [7:0] dot_ref, dot_new, dot_bad);
`define P(v) .clk(clk), .rstn(rstn), .addr(addr), .wr(wr), .wdat(wdat), .hres(hres), .vres(vres), .vd1(vd1), \
	.field(field), .hfreq(hfreq), .hcomp(hcomp), .vpstart(vpstart), .vblank(vblank), .hvbgn(hvbgn), .hvend(hvend), \
	.vvbgn(vvbgn), .vvend(vvend), .line(line_``v), .dot(dot_``v)
	ref_wrap r(`P(ref)); new_wrap n(`P(new)); bad_wrap b(`P(bad));
endmodule
