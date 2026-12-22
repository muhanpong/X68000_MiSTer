// SPDX-License-Identifier: GPL-3.0-or-later
// the framework's scaler (r) and the X68030 build's copy (n) on the same inputs
module top(input i_clk,i_ce,i_hs,i_vs,i_fl,i_de,o_clk,o_ce,avl_clk,reset_na,vrr,poly_wr,
 input [23:0] i_rgb, input [4:0] mode,
 input [11:0] htotal,hsstart,hsend,hdisp,hmin,hmax,vtotal,vsstart,vsend,vdisp,vmin,vmax,vrrmax,poly_a,
 input [9:0] poly_dw, input wt, input r_dv,n_dv, input [127:0] r_rd,n_rd,
 output [23:0] r_rgb,n_rgb, output r_hs,r_vs,r_de,r_vbl,r_brd,n_hs,n_vs,n_de,n_vbl,n_brd, output [15:0] r_ll,n_ll,
 output [7:0] r_bc,n_bc, output [127:0] r_wd,n_wd, output [27:0] r_ad,n_ad, output r_wr,n_wr,r_re,n_re, output [15:0] r_be,n_be);
`define COMMON .i_clk(i_clk),.i_ce(i_ce),.i_hs(i_hs),.i_vs(i_vs),.i_fl(i_fl),.i_de(i_de),.o_clk(o_clk),.o_ce(o_ce), \
 .avl_clk(avl_clk),.reset_na(reset_na),.vrr(vrr),.poly_wr(poly_wr),.i_rgb(i_rgb),.mode(mode), \
 .htotal(htotal),.hsstart(hsstart),.hsend(hsend),.hdisp(hdisp),.hmin(hmin),.hmax(hmax), \
 .vtotal(vtotal),.vsstart(vsstart),.vsend(vsend),.vdisp(vdisp),.vmin(vmin),.vmax(vmax),.vrrmax(vrrmax), \
 .poly_a(poly_a),.poly_dw(poly_dw),.avl_waitrequest(wt)
ref_wrap r(`COMMON,.avl_readdatavalid(r_dv),.avl_readdata(r_rd),.o_rgb(r_rgb),.o_hs(r_hs),.o_vs(r_vs),.o_de(r_de),.o_vbl(r_vbl),.o_brd(r_brd),
 .o_lltune(r_ll),.avl_burstcount(r_bc),.avl_writedata(r_wd),.avl_address(r_ad),.avl_write(r_wr),.avl_read(r_re),.avl_byteenable(r_be));
new_wrap n(`COMMON,.avl_readdatavalid(n_dv),.avl_readdata(n_rd),.o_rgb(n_rgb),.o_hs(n_hs),.o_vs(n_vs),.o_de(n_de),.o_vbl(n_vbl),.o_brd(n_brd),
 .o_lltune(n_ll),.avl_burstcount(n_bc),.avl_writedata(n_wd),.avl_address(n_ad),.avl_write(n_wr),.avl_read(n_re),.avl_byteenable(n_be));
endmodule
