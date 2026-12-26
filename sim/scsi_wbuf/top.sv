// SPDX-License-Identifier: GPL-3.0-or-later
// The disks from the SCSI bus to the MiSTer's own bus: diskemu (with its
// sasidev target and, with WBUF 1, scsi_wbuf) and the framework's hps_io,
// wired as in X68K_top and X68000.sv.  With XDF defined also the XDF mode's
// diskemu_misterFDC, which then has ID 0 and two floppies.  tb.cpp is the
// initiator, the floppy controller's requests and the MiSTer program.
module top (
	input         clk, ce, rstn,
	input   [7:0] din, output [7:0] dout,
	input         sel, ack, rst, output bsy, req, io, cd, msg,
	input   [7:0] mounted, input [31:0] size,
	input  [31:0] fdsize,
	input   [1:0] f_unit, input [6:0] f_track, input f_head, input [4:0] f_sect, input [9:0] f_addr, input [7:0] f_wdat,
	input         f_rd, f_wr, f_sync, output f_busy, output [7:0] f_rdat,
	output        pending,	// a request to the MiSTer, or its transfer
	input  [15:0] hps_din, input hps_strobe, hps_enable, output [15:0] hps_dout
);
wire [31:0] sd_lba; wire [7:0] sd_rd, sd_wr, sd_ack; wire [13:0] sd_buff_addr; wire [5:0] sd_blk_cnt;
wire [7:0] sd_buff_dout, sd_buff_din; wire sd_buff_wr;
wire [45:0] HPS_BUS; wire [35:0] EXT_BUS; wire [21:0] gamma_bus;
assign HPS_BUS[31:16] = hps_din;
assign HPS_BUS[33] = hps_strobe;
assign HPS_BUS[34] = hps_enable;
assign HPS_BUS[35] = 1'b0;
assign HPS_BUS[45:38] = 8'd0;
assign EXT_BUS[15:0] = 16'd0;
assign EXT_BUS[32] = 1'b0;
assign hps_dout = HPS_BUS[15:0];

assign pending = |sd_rd | |sd_wr | |sd_ack;

localparam CONF_STR = "TEST;;";
hps_io #(.CONF_STR(CONF_STR), .VDNUM(8)) hps_io (
	.clk_sys(clk), .HPS_BUS(HPS_BUS), .EXT_BUS(EXT_BUS), .gamma_bus(gamma_bus),
	.sd_lba('{sd_lba,sd_lba,sd_lba,sd_lba,sd_lba,sd_lba,sd_lba,sd_lba}),
	.sd_blk_cnt('{8{sd_blk_cnt}}),
	.sd_rd(sd_rd), .sd_wr(sd_wr), .sd_ack(sd_ack),
	.sd_buff_addr(sd_buff_addr), .sd_buff_dout(sd_buff_dout),
	.sd_buff_din('{sd_buff_din,sd_buff_din,sd_buff_din,sd_buff_din,sd_buff_din,sd_buff_din,sd_buff_din,sd_buff_din}),
	.sd_buff_wr(sd_buff_wr)
);

`ifdef XDF
localparam DM = 1'b1;
`else
localparam DM = 1'b0;
`endif
wire [255:0] slotsize = {size, size, size, size, 32'd0, size, fdsize, fdsize};
wire [7:0] mist_ack = DM ? {4'b0000, sd_ack[3:0]} : {sd_ack[7:5], sd_ack[4], sd_ack[3:2], |sd_ack[1:0], |sd_ack[1:0]};
wire [31:0] d_lba, xm_lba, x_lba; wire [7:0] d_rd, d_wr, d_buffdin, xm_buffdin, x_idsel, x_rddat, x_wrdat; wire [3:0] xm_rd, xm_wr;
wire [63:0] x_cap; wire [8:0] x_sectaddr; wire x_bufbusy, x_rdreq, x_wrreq, x_syncreq;
wire d_on = !DM || d_rd[7:4] != 0 || d_wr[7:4] != 0;
assign sd_rd = DM ? {d_rd[7:4], xm_rd} : d_rd;
assign sd_wr = DM ? {d_wr[7:4], xm_wr} : d_wr;
assign sd_lba = d_on ? d_lba : xm_lba;
assign sd_buff_din = d_on ? d_buffdin : xm_buffdin;
`ifdef XDF
diskemu_misterFDC xdf (
	.sxs0_idsel(x_idsel), .sxs0_cap(x_cap), .sxs0_lba(x_lba), .sxs0_rdreq(x_rdreq), .sxs0_wrreq(x_wrreq), .sxs0_syncreq(x_syncreq),
	.sxs0_sectaddr(x_sectaddr), .sxs0_rddat(x_rddat), .sxs0_wrdat(x_wrdat), .sxs0_bufbusy(x_bufbusy),
	.fdc_sys_ce(ce), .mist_mounted(mounted[3:0]), .mist_readonly(4'd0), .mist_imgsize({32'd0, size}), .mist_slotsize(slotsize[127:0]),
	.mist_ack(mist_ack[3:0]), .mist_rd(xm_rd), .mist_wr(xm_wr), .mist_lba(xm_lba),
	.mist_buffaddr(sd_buff_addr[8:0]), .mist_buffdout(sd_buff_dout), .mist_buffwr(sd_buff_wr), .mist_buffdin(xm_buffdin),
	.sclk(clk), .prstn(rstn), .srstn(rstn));
assign f_busy = xdf.fdc.sectbusy; assign f_rdat = xdf.fdc.rddat;
`else
assign xm_rd = 0; assign xm_wr = 0; assign xm_lba = 0; assign xm_buffdin = 0; assign x_idsel = 0; assign x_cap = 0; assign x_rddat = 0; assign x_bufbusy = 0;
assign f_busy = 0; assign f_rdat = 0;
`endif

diskemu de (
	.sasi_din(din), .sasi_sel(sel), .sasi_ack(ack), .sasi_rst(rst),
	.disk_mode(DM),
	.sxs0_idsel(x_idsel), .sxs0_cap(x_cap), .sxs0_rddat(x_rddat), .sxs0_bufbusy(x_bufbusy),
	.sxs0_lba(x_lba), .sxs0_rdreq(x_rdreq), .sxs0_wrreq(x_wrreq), .sxs0_syncreq(x_syncreq), .sxs0_sectaddr(x_sectaddr), .sxs0_wrdat(x_wrdat),
	.fdc_useln(2'b11), .fdc_motorn(2'b11), .fdc_wrenn(1'b1), .fdc_wrbitn(1'b1),
	.fdc_stepn(1'b1), .fdc_sdirn(1'b1), .fdc_siden(1'b1), .fdc_eject(2'b00),
	.fdc_trackwid(1'b1), .fdc_dencity(1'b0), .fdc_rpm(1'b1), .fdc_mfm(1'b1),
	.fde_ramrdat(16'd0), .fde_ramwait(1'b0),
	.fec_ramaddrl(8'd0), .fec_ramwe(1'b0), .fec_ramwdat(16'd0), .fec_rambusy(1'b0),
	.fec_fdsync(2'b00),
	.sram_cs(1'b0), .sram_addr(13'd0), .sram_wdat(16'd0), .sram_rd(1'b0), .sram_wr(2'b00),
	.sram_wp(1'b0), .sram_ld(1'b0), .sram_st(1'b0), .sram_ram_q_a(16'd0), .sram_ram_q_b(8'd0),
	.mist_mounted(DM ? {mounted[7:4], 4'd0} : mounted), .mist_readonly(8'd0), .mist_imgsize({32'd0, size}),
	.mist_slotsize(slotsize),
	.mist_ack(DM ? {mist_ack[7:4], 4'd0} : mist_ack),
	.mist_buffaddr(sd_buff_addr[8:0]), .mist_buffaddrh(sd_buff_addr[11:9]), .mist_blkcnt(sd_blk_cnt),
	.mist_buffdout(sd_buff_dout), .mist_buffwr(sd_buff_wr), .mist_buffdin(d_buffdin),
	.mist_lba(d_lba), .mist_rd(d_rd), .mist_wr(d_wr),
	.fclk(clk), .fd_ce(ce), .sclk(clk), .sys_ce(ce), .rclk(clk), .ram_ce(1'b1), .rstn(rstn),
	.sasi_dout(dout), .sasi_bsy(bsy), .sasi_req(req), .sasi_io(io), .sasi_cd(cd), .sasi_msg(msg)
);
endmodule
