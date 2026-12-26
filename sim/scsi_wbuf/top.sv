// SPDX-License-Identifier: GPL-3.0-or-later
// The SCSI disks from the SCSI bus to the MiSTer's own bus: diskemu (with
// its sasidev target and, with WBUF 1, scsi_wbuf) and the framework's hps_io,
// wired as in X68K_top and X68000.sv.  tb.cpp is the initiator and the
// MiSTer program.
module top (
	input         clk, ce, rstn,
	input   [7:0] din, output [7:0] dout,
	input         sel, ack, rst, output bsy, req, io, cd, msg,
	input   [7:0] mounted, input [31:0] size,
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

diskemu de (
	.sasi_din(din), .sasi_sel(sel), .sasi_ack(ack), .sasi_rst(rst),
	.disk_mode(1'b0),
	.sxs0_idsel(8'd0), .sxs0_cap(64'd0), .sxs0_rddat(8'd0), .sxs0_bufbusy(1'b0),
	.fdc_useln(2'b11), .fdc_motorn(2'b11), .fdc_wrenn(1'b1), .fdc_wrbitn(1'b1),
	.fdc_stepn(1'b1), .fdc_sdirn(1'b1), .fdc_siden(1'b1), .fdc_eject(2'b00),
	.fdc_trackwid(1'b1), .fdc_dencity(1'b0), .fdc_rpm(1'b1), .fdc_mfm(1'b1),
	.fde_ramrdat(16'd0), .fde_ramwait(1'b0),
	.fec_ramaddrl(8'd0), .fec_ramwe(1'b0), .fec_ramwdat(16'd0), .fec_rambusy(1'b0),
	.fec_fdsync(2'b00),
	.sram_cs(1'b0), .sram_addr(13'd0), .sram_wdat(16'd0), .sram_rd(1'b0), .sram_wr(2'b00),
	.sram_wp(1'b0), .sram_ld(1'b0), .sram_st(1'b0), .sram_ram_q_a(16'd0), .sram_ram_q_b(8'd0),
	.mist_mounted(mounted), .mist_readonly(8'd0), .mist_imgsize({32'd0, size}),
	.mist_slotsize({size, size, size, size, 32'd0, size, 64'd0}),
	.mist_ack({sd_ack[7:5], sd_ack[4], sd_ack[3:2], |sd_ack[1:0], |sd_ack[1:0]}),
	.mist_buffaddr(sd_buff_addr[8:0]), .mist_buffaddrh(sd_buff_addr[11:9]), .mist_blkcnt(sd_blk_cnt),
	.mist_buffdout(sd_buff_dout), .mist_buffwr(sd_buff_wr), .mist_buffdin(sd_buff_din),
	.mist_lba(sd_lba), .mist_rd(sd_rd), .mist_wr(sd_wr),
	.fclk(clk), .fd_ce(ce), .sclk(clk), .sys_ce(ce), .rclk(clk), .ram_ce(1'b1), .rstn(rstn),
	.sasi_dout(dout), .sasi_bsy(bsy), .sasi_req(req), .sasi_io(io), .sasi_cd(cd), .sasi_msg(msg)
);
endmodule
