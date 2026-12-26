// SPDX-License-Identifier: GPL-3.0-or-later
// Parts of the XDF circuit for the test: dpssram (altsyncram, both ports with
// registered addresses and unregistered outputs), and in place of the floppy
// controller the test bench's own requests for bytes of a sector.
module dpssram #(parameter awidth = 8, dwidth = 8) (
	input [awidth-1:0] addr1, addr2, input [dwidth-1:0] wdat1, wdat2, input wr1, wr2, clk,
	output [dwidth-1:0] rdat1, rdat2
);
reg [dwidth-1:0] m [0:(1<<awidth)-1]; reg [awidth-1:0] a1, a2;
always @(posedge clk) begin a1 <= addr1; a2 <= addr2; if (wr1) m[addr1] <= wdat1; if (wr2) m[addr2] <= wdat2; end
assign rdat1 = m[a1]; assign rdat2 = m[a2];
endmodule

module fdc_mister #(parameter maxtrack = 0, preseek = 0, drives = 2, wtrack = 7, wsect = 5, TCtout = 0, sfreq = 0) (
	input RDn, WRn, CSn, A0, DACKn, TC, WAITIN, sectbusy, readonly, fmterr, hd80, is2hs, seekwait, txwait, ismode, hmssft, bitsft, sys_ce, clk, rstn,
	input [7:0] WDAT, rddat, rxN, input [1:0] ready, dsel, input [4:0] sectspt,
	output [7:0] RDAT, wrdat, output DATOE, DRQ, INTn, head, rdreq, wrreq, syncreq, mfm, busy,
	output [1:0] unit, sectsize, output [6:0] track, output [4:0] sect, output [9:0] sectaddr
);
assign RDAT = 0; assign DATOE = 0; assign DRQ = 0; assign INTn = 1; assign mfm = 1; assign busy = 0; assign sectsize = 2;
assign unit = top.f_unit; assign track = top.f_track; assign head = top.f_head; assign sect = top.f_sect; assign sectaddr = top.f_addr;
assign wrdat = top.f_wdat; assign rdreq = top.f_rd; assign wrreq = top.f_wr; assign syncreq = top.f_sync;
endmodule
