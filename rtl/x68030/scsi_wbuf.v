//--------------------------------------------------------------------------//
//  scsi_wbuf.v - write buffer between the SCSI disks (sasidev) and the     //
//  MiSTer's image interface, for the X68030MMU build                       //
//--------------------------------------------------------------------------//
// SPDX-License-Identifier: GPL-3.0-or-later
//
// diskemu's one-sector buffers read each 512-byte sector before it is
// overwritten and then write it back alone, and the MiSTer program waits for
// the SD card at every write (O_SYNC). A SCSI WRITE always covers whole
// sectors, so none has to be read first; here they are collected in two
// halves of 4 KB (8 sectors, at multiples of 8) and each half goes out as one
// request of up to 8 blocks while the other one fills.
//
// * A half goes out when its last sector is complete or with the last sector
//   of the command. The target waits (busy) after the command's last byte
//   until the MiSTer has taken everything, so nothing is left here once the
//   initiator has its status: as before, and no later than before.
// * A command broken off (bus reset) leaves complete sectors behind; they go
//   out as soon as the bus is free. An incomplete one is dropped.
// * done: a request is over. diskemu then forgets the sectors it has read, as
//   one of them may be among those just written.
// * One request at a time. diskemu's arbiter serves it before any read (req,
//   grant), so a read never sees the image without the writes before it.
//
// clk with the enable ce, as sasidev and diskemu.

module scsi_wbuf (
	input             clk,
	input             ce,
	input             rstn,

	// sasidev: a byte to write (one ce), its place, and no command running
	input             wrreq,
	input             last,		// this is the command's last sector
	input       [2:0] id,
	input      [31:0] lba,
	input       [8:0] off,
	input       [7:0] wrdat,
	input             free,		// the SCSI bus is free
	output            busy,

	// diskemu's arbiter
	output            req,
	input             grant,
	output reg        done,

	// MiSTer image interface: slot 2 is ID 0, slots 4-7 are IDs 2-5
	output reg  [7:0] mist_wr,
	output     [31:0] mist_lba,
	output      [5:0] mist_blkcnt,	// blocks - 1
	input       [7:0] mist_ack,
	input      [11:0] mist_buffaddr,
	output reg  [7:0] mist_buffdin
);

// the half being filled: its complete sectors
reg         f_v;
reg  [31:0] f_lba;		// first
reg   [2:0] f_last;		// last, low bits
reg   [2:0] f_id;

// the request
reg         o_v;
reg  [31:0] o_lba;
reg   [2:0] o_cnt;
reg   [2:0] o_id;
reg   [1:0] h;

reg         pend;		// a byte waits to be stored
reg         hold;		// the half waits to go out ...
reg         fin;		// ... and the target for the end of the request

// only a command after one that was broken off can find its half still in use
wire store = pend && !hold && !(o_v && o_lba[3] == lba[3]);
wire slast = store && off == 9'd511;

assign busy = pend | hold;
assign req  = o_v;

wire  [2:0] slot = (o_id == 3'd0) ? 3'd2 : o_id + 3'd2;

always @(posedge clk) begin
	if (!rstn) begin
		f_v <= 1'b0; f_lba <= 32'd0; f_last <= 3'd0; f_id <= 3'd0;
		o_v <= 1'b0; o_lba <= 32'd0; o_cnt <= 3'd0; o_id <= 3'd0; h <= 2'd0;
		pend <= 1'b0; hold <= 1'b0; fin <= 1'b0; done <= 1'b0; mist_wr <= 8'd0;
	end
	else if (ce) begin
		done <= 1'b0;

		if (wrreq) pend <= 1'b1;
		else if (store || free) pend <= 1'b0;

		if (slast) begin
			f_v <= 1'b1;
			f_last <= lba[2:0];
			if (!f_v) begin f_lba <= lba; f_id <= id; end
			if (last || lba[2:0] == 3'd7) begin hold <= 1'b1; fin <= last; end
		end
		else if (hold) begin
			if (f_v && !o_v) begin
				o_v <= 1'b1; o_lba <= f_lba; o_cnt <= f_last - f_lba[2:0]; o_id <= f_id;
				f_v <= 1'b0;
				if (!fin) hold <= 1'b0;
			end
			else if (!f_v && !o_v) hold <= 1'b0;
		end
		else if (free && f_v && !pend) begin hold <= 1'b1; fin <= 1'b0; end

		case (h)
		2'd0: if (o_v && grant) begin mist_wr <= 8'd1 << slot; h <= 2'd1; end
		2'd1: if (mist_ack[slot]) begin mist_wr <= 8'd0; h <= 2'd2; end
		default: if (!mist_ack[slot]) begin o_v <= 1'b0; done <= 1'b1; h <= 2'd0; end
		endcase
	end
end

assign mist_lba    = o_lba;
assign mist_blkcnt = {3'd0, o_cnt};

// two halves of 4 KB, by the block number's low bits
(* ramstyle = "M10K, no_rw_check" *) reg [7:0] m [0:8191];
wire [2:0] rsec = o_lba[2:0] + mist_buffaddr[11:9];
always @(posedge clk) begin
	if (ce && store) m[{lba[3:0], off}] <= wrdat;
	mist_buffdin <= m[{o_lba[3], rsec, mist_buffaddr[8:0]}];
end

endmodule
