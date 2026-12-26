// SPDX-License-Identifier: GPL-3.0-or-later
// Harness top for tb.cpp: the X68030's SCSI as X68K_top wires it.
//   mb89352 (rtl/x68030) - the SCSI bus - diskemu (rtl/diskemu, LEAN 1 and
//   SCSI0 1 as in the X68030 build, VHDL turned into Verilog by GHDL) with
//   its sasidev target, ID 0 and IDs 2-5, behind the MiSTer image interface
//   (mist_*) that tb.cpp serves like x68_media.
// The processor side (cs/addr/rd/wr) is driven by tb.cpp the way the core's
// memory map answers an I/O cycle: iowait holds the acknowledge.  The SPC's
// interrupt goes through x68030_int1 as in X68K_top.
module scsi_top #(
	parameter TICK    = 1024,
	parameter WAITMAX = 22'h3fffff
)(
	input         clk,
	input         rstn,

	input         cs,
	input   [3:0] addr,
	input         rd,
	input         wr,
	input   [7:0] wdat,
	output  [7:0] rdat,
	output        iowait,
	output        irq,		// the SPC's line
	output        dreq,

	// level 1 through x68030_int1 (no IOC source here)
	output        int1,
	output  [7:0] vect1,
	input         iack1,
	input   [7:0] ivack1,

	input   [7:0] mist_mounted,
	input  [63:0] mist_imgsize,
	input   [7:0] mist_ack,
	input  [11:0] mist_buffaddr,
	input   [7:0] mist_buffdout,
	input         mist_buffwr,
	output [31:0] mist_lba,
	output  [7:0] mist_rd,
	output  [7:0] mist_wr,
	output  [7:0] mist_buffdin,
	output  [5:0] mist_blkcnt,

	// the bus, for the log
	output        p_sel,
	output        p_bsy,
	output        p_req,
	output        p_ack,
	output        p_rst,
	output  [2:0] p_phase
);

reg [1:0] div = 2'd0;
reg       sys_ce = 1'b0;
always @(posedge clk) begin
	div <= div + 2'd1;
	sys_ce <= &div;
end

wire [7:0] h2c, c2h;
wire       sel, ack, rst, bsy, req, io, cd, msg;

mb89352 #(.TICK(TICK), .WAITMAX(WAITMAX)) spc (
	.clk(clk), .ce(sys_ce), .rstn(rstn),
	.cs(cs), .addr(addr), .rd(rd), .wr(wr), .wdat(wdat),
	.rdat(rdat), .doe(), .iowait(iowait), .irq(irq), .dreq(dreq),
	.dout(h2c), .din(c2h), .sel_o(sel), .atn_o(), .ack_o(ack), .rst_o(rst),
	.bsy(bsy), .req(req), .io(io), .cd(cd), .msg(msg)
);

diskemu de (
	.sasi_din(h2c), .sasi_sel(sel), .sasi_ack(ack), .sasi_rst(rst),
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
	.mist_mounted(mist_mounted), .mist_readonly(8'd0), .mist_imgsize(mist_imgsize),
	.mist_ack(mist_ack), .mist_buffaddr(mist_buffaddr[8:0]), .mist_buffaddrh(mist_buffaddr[11:9]), .mist_blkcnt(mist_blkcnt), .mist_buffdout(mist_buffdout),
	.mist_buffwr(mist_buffwr),
	.fclk(clk), .fd_ce(sys_ce), .sclk(clk), .sys_ce(sys_ce), .rclk(clk), .ram_ce(1'b1),
	.rstn(rstn),
	.sasi_dout(c2h), .sasi_bsy(bsy), .sasi_req(req), .sasi_io(io), .sasi_cd(cd),
	.sasi_msg(msg), .sasi_scsi(),
	.sxsi_bsy(), .sxsi_req(), .sxsi_io(), .sxsi_cd(), .sxsi_msg(), .sxsi_dout(),
	.sxs0_lba(), .sxs0_rdreq(), .sxs0_wrreq(), .sxs0_syncreq(), .sxs0_sectaddr(), .sxs0_wrdat(),
	.fdc_readyn(), .fdc_rdbitn(), .fdc_track0n(), .fdc_indexn(), .fdc_wprotn(), .fdc_indisk(),
	.fde_tracklen(), .fde_ramaddr(), .fde_ramwdat(), .fde_ramwr(),
	.fec_ramaddrh(), .fec_ramrdat(), .fec_ramrd(), .fec_ramwr(),
	.sram_rdat(), .sram_ram_addr_a(), .sram_ram_addr_b(), .sram_ram_byteena_a(),
	.sram_ram_data_a(), .sram_ram_data_b(), .sram_ram_wren_a(), .sram_ram_wren_b(),
	.mist_lba(mist_lba), .mist_rd(mist_rd), .mist_wr(mist_wr), .mist_buffdin(mist_buffdin),
	.initdone(), .busy()
);

x68030_int1 im (
	.clk(clk), .ce(sys_ce), .rstn(rstn),
	.ioc_int(1'b0), .ioc_vect(8'h40), .spc_irq(irq),
	.int1(int1), .vect1(vect1), .iack1(iack1), .ivack1(ivack1), .ioc_iack()
);

assign p_sel = sel;
assign p_bsy = bsy;
assign p_req = req;
assign p_ack = ack;
assign p_rst = rst;
assign p_phase = {msg, cd, io};

endmodule
