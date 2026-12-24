// SPDX-License-Identifier: GPL-3.0-or-later
// See run.sh.
`timescale 1ns/1ps
module tb;
parameter SLOT = 1;

reg clk = 0; always #12.5 clk = ~clk;
reg [1:0] div = 0; reg ce = 0;
always @(posedge clk) begin div <= div + 2'd1; ce <= &div; end

reg [127:0] status = 0;
reg   [7:0] img_mounted = 0;
reg  [63:0] img_size = 0;
wire        rst;
wire  [7:0] mounted;
wire [255:0] slotsize;
mounts m(.clk_sys(clk), .RESET(1'b0), .buttons(2'b00), .status(status), .ioctl_download(1'b0),
	.img_mounted(img_mounted), .img_size(img_size), .fdeject(2'b00), .rst(rst), .mounted(mounted), .slotsize(slotsize));

// X68K_top: the disk circuits leave reset some clocks after the core does
reg [7:0] rd = 0;
always @(posedge clk) rd <= rst ? 8'd0 : {rd[6:0], 1'b1};
wire rstn = rd[7];

reg        disk_mode = 0;          // 1: XDF
reg  [7:0] sdo = 0;                // initiator to target
reg        sel = 0, ack = 0;
wire [7:0] sdi;
wire       bsy, req, io, cd, msg;
wire [7:0] x_idsel;
wire [63:0] x_cap;

diskemu d88(
	.sasi_din(sdo), .sasi_dout(sdi), .sasi_sel(sel), .sasi_bsy(bsy), .sasi_req(req), .sasi_ack(ack),
	.sasi_io(io), .sasi_cd(cd), .sasi_msg(msg), .sasi_rst(1'b0),
	.disk_mode(disk_mode), .sxs0_idsel(x_idsel), .sxs0_cap(x_cap),
	.mist_mounted(disk_mode ? {mounted[7:4], 4'd0} : mounted), .mist_readonly(8'd0),
	.mist_imgsize(img_size), .mist_slotsize(slotsize), .mist_ack(8'd0),
	.fclk(clk), .fd_ce(1'b1), .sclk(clk), .sys_ce(ce), .rclk(clk), .ram_ce(1'b1), .rstn(rstn));

diskemu_misterFDC xdf(
	.sasi_sel(1'b0), .sxs0_idsel(x_idsel), .sxs0_cap(x_cap), .fdc_sys_ce(ce),
	.mist_mounted(disk_mode ? mounted[3:0] : 4'd0), .mist_readonly(4'd0),
	.mist_imgsize(img_size), .mist_slotsize(slotsize[127:0]), .mist_ack(4'd0),
	.sclk(clk), .prstn(rstn), .srstn(rstn));

integer wrong = 0;

// MiSTer: the size in 16-bit words, low first, then which slot it is for
task mount(input integer slot, input [63:0] size);
	for (int k = 0; k < 4; k++) begin repeat (40) @(posedge clk); img_size[16*k +: 16] <= size[16*k +: 16]; end
	repeat (100) @(posedge clk);
	img_mounted <= 8'd1 << slot; repeat (30) @(posedge clk); img_mounted <= 0;
	repeat (2000) @(posedge clk);
endtask
task reset_core;
	status[0] <= 1; repeat (3000) @(posedge clk); status[0] <= 0;
	wait (!rst); repeat (3000) @(posedge clk);
endtask

task wait_req(output bit ok);
	ok = 0;
	for (int k = 0; k < 4000 && !ok; k++) begin @(posedge clk); if (req) ok = 1; end
	repeat (12) @(posedge clk);
endtask
task pulse_ack;
	ack <= 1; while (req) @(posedge clk); repeat (12) @(posedge clk); ack <= 0; repeat (12) @(posedge clk);
endtask
// READ CAPACITY(10); size 0: no answer
task capacity(input integer id, output [63:0] size);
	reg [31:0] lba, len; bit ok;
	lba = 0; len = 0; size = 0;
	sdo <= 8'd1 << id; sel <= 1;
	for (int k = 0; k < 400 && !bsy; k++) @(posedge clk);
	sel <= 0; repeat (12) @(posedge clk);
	if (bsy) begin
		for (int k = 0; k < 10; k++) begin wait_req(ok); sdo <= k == 0 ? 8'h25 : 8'h00; repeat (4) @(posedge clk); pulse_ack; end
		for (int k = 0; k < 8; k++) begin wait_req(ok); if (k < 4) lba = {lba[23:0], sdi}; else len = {len[23:0], sdi}; pulse_ack; end
		for (int k = 0; k < 2; k++) begin wait_req(ok); pulse_ack; end
		repeat (200) @(posedge clk);
		size = ({32'd0, lba} + 64'd1) * len;
	end
endtask
task expect_cap(input integer id, input [63:0] want);
	reg [63:0] got;
	capacity(id, got);
	$display("  ID %0d: %0d bytes%s", id, got, got == want ? "" : $sformatf("   WRONG, the image has %0d", want));
	if (got != want) wrong++;
endtask
// sector bytes a track and side the XDF circuit works with
task expect_xdf(input [13:0] want);
	$display("  XDF drive 0: %0d bytes a track%s", xdf.bpt_0, xdf.bpt_0 == want ? "" : $sformatf("   WRONG, the image has %0d", want));
	if (xdf.bpt_0 != want) wrong++;
endtask

localparam [63:0] HD = 64'h4000_0000, HD2 = 64'd104857600, SRAM = 64'd16384, XDF12 = 64'h12C000;
initial begin
	repeat (20) @(posedge clk);
	status[0] <= 1; repeat (20) @(posedge clk);
	$display("start: hard disk (ID 0), second disk (ID 2), then the SRAM file");
	mount(2, HD); mount(4, HD2); mount(3, SRAM);
	reset_core;
	expect_cap(0, HD); expect_cap(2, HD2); expect_cap(3, 0);
	$display("another hard disk image while running (this resets the core)");
	mount(2, HD2 * 2); wait (!rst); repeat (3000) @(posedge clk);
	expect_cap(0, HD2 * 2); expect_cap(2, HD2);
	$display("a floppy taken out, then a reset");
	mount(1, 0); reset_core;
	expect_cap(0, HD2 * 2); expect_cap(2, HD2);
	$display("XDF: a 1.2 MB floppy, then the SRAM file, then a reset");
	disk_mode <= 1; mount(0, XDF12); mount(3, SRAM); reset_core;
	expect_xdf(14'd7680); expect_cap(0, HD2 * 2);
	if (wrong == 0) $display("ALL RIGHT"); else $display("%0d wrong", wrong);
	$finish;
end
initial begin #60_000_000; $display("TIMEOUT: reset %b slots %b bus bsy %b req %b io %b cd %b msg %b sel %b ack %b", rst, mounted, bsy, req, io, cd, msg, sel, ack); $finish; end
endmodule
