//--------------------------------------------------------------------------//
// x68030_l2: a second-level cache between the AP68030's native port and    //
// the bridge's own native-port requests (x68030_cpu, FAST).                //
//                                                                          //
// Two ways of 1 << SB lines of 16 bytes (SB 9: 16 KB, SB 12: 128 KB), for  //
// main RAM ($000000-$BFFFFF) and the memory above 16 MB ($01000000-        //
// $07FFFFFF, x68030_xmem); the rest of what the native port carries (ROM   //
// reads) passes through.                                                   //
//                                                                          //
// * A read that hits is answered from the third clock after it is taken,   //
//   a longword a clock, without the X68000 bus or the memory controller.   //
// * A read that misses fetches its whole line, the longword asked for      //
//   first; the processor gets its data as it arrives.  The line goes to    //
//   the way that was not filled last.                                      //
// * Writes go through. They change a line that is held, never bring one    //
//   in, and are answered at once: up to 8 wait here for the bridge, which  //
//   does them in order. Read misses wait for them here, and X68000 bus     //
//   cycles in the bridge (d_wq), so nothing the processor does can see     //
//   them out of order.                                                     //
// * What else writes main RAM drops both lines of the set it hits: the     //
//   DMAC (inv_a) and the processor's own cycles on the X68000 bus (inv_b). //
//                                                                          //
// It holds nothing that main RAM does not, so CACR and cache inhibited     //
// pages do not concern it. A reset empties it (a clock for each set; reads //
// and writes wait).                                                        //
//--------------------------------------------------------------------------//

module x68030_l2
#(
	parameter SB = 9                 // sets: 1 << SB
)
(
	input             clk,
	input             reset_n,

	// the processor's native port; cpu_ce: its clock enable
	input             cpu_ce,
	input             u_req,       // with the address match
	input             u_rw,
	input             u_burst,
	input      [26:0] u_addr,
	input       [3:0] u_be,
	input      [31:0] u_wdata,
	output            u_ready,
	output reg        u_valid,
	output reg        u_last,
	output reg  [1:0] u_word,
	output reg [31:0] u_rdata,

	// to the bridge, the same port; d_ce in place of the clock enable
	output reg        d_req,
	output reg        d_rw,
	output reg        d_burst,
	output reg [26:0] d_addr,
	output reg  [3:0] d_be,
	output reg [31:0] d_wdata,
	output            d_ce,
	output            d_wq,        // writes are waiting here
	output            idle,        // nothing is asked for, under way or waiting
	input             d_ready,
	input             d_valid,
	input             d_last,
	input       [1:0] d_word,
	input      [31:0] d_rdata,

	// lines to drop: one-clock pulses
	input             inv_a,
	input      [23:4] inv_a_addr,
	input             inv_b,
	input      [23:4] inv_b_addr
);

// A line's tag is A26 down to A(SB+4); $C00000-$FFFFFF is never cached, and
// its last tag marks an empty line.
localparam TB = 23 - SB;
localparam [TB-1:0] EMPTY = 27'h0FFFFFF >> (SB + 4);

localparam S_CLR  = 3'd0,   // emptying the tags
           S_IDLE = 3'd1,
           S_LOOK = 3'd2,   // read: tags and first longword are out of the RAMs
           S_HIT  = 3'd3,   // read: the other longwords of a burst
           S_WLK  = 3'd4,   // write: the tags are out of the RAM
           S_MISS = 3'd5,   // read: waiting for the writes before it to finish
           S_FILL = 3'd6,   // read: longwords from the bridge
           S_TAG  = 3'd7;   // the line is complete

reg  [2:0] st = S_CLR;
reg [SB-1:0] clr_n = 0;
reg [26:2] r_addr;
reg        r_burst, r_cache, r_first, r_kill, r_way;
reg  [3:0] r_be;
reg [31:0] r_wd;
reg  [1:0] n, left;          // S_HIT: the longword at the RAM's output, how many after it
reg        d_wbusy;          // a write is with the bridge
reg        d_rbusy;          // the fill has been taken by the bridge

//---------------------------------------------------------------------------
// writes for the bridge
//---------------------------------------------------------------------------
(* ramstyle = "MLAB, no_rw_check" *) reg [60:0] wq [0:7];
reg  [2:0] wq_w, wq_r;
reg  [3:0] wq_n = 4'd0;
wire       wq_any  = (wq_n != 4'd0);
wire       wq_full = wq_n[3];
wire       wq_pop  = wq_any & ~d_wbusy & ~d_req & ~d_rbusy & (st != S_FILL);
wire [60:0] wq_q   = wq[wq_r];
assign     d_wq    = wq_any;
assign     idle    = (st == S_IDLE) & ~u_valid & ~wq_any & ~d_req & ~d_wbusy & ~d_rbusy;

wire adv  = ~u_valid | cpu_ce;       // the output register is free at this edge
wire take = u_req & u_ready & cpu_ce;
assign u_ready = (st == S_IDLE) & (u_rw | ~wq_full);
assign d_ce    = adv;

//---------------------------------------------------------------------------
// tags and data: one read port, one write port each. The tags' top bits,
// one of each way, are equal when way 0 was filled last.
//---------------------------------------------------------------------------
reg    [1:0] tag_we;
reg [SB-1:0] tag_wa;
reg   [TB:0] tag_wd0, tag_wd1, t0, t1;
(* ramstyle = "M10K, no_rw_check" *) reg [TB:0] tag0 [0:(1<<SB)-1];
(* ramstyle = "M10K, no_rw_check" *) reg [TB:0] tag1 [0:(1<<SB)-1];

wire [SB-1:0] u_set = u_addr[SB+3:4];
wire [SB-1:0] r_set = r_addr[SB+3:4];
always @(posedge clk) begin
	if (tag_we[0]) tag0[tag_wa] <= tag_wd0;
	if (tag_we[1]) tag1[tag_wa] <= tag_wd1;
	t0 <= tag0[(st == S_IDLE) ? u_set : r_set];
	t1 <= tag1[(st == S_IDLE) ? u_set : r_set];
end

wire hit0 = r_cache & (t0[TB-1:0] == r_addr[26:SB+4]);
wire hit1 = r_cache & (t1[TB-1:0] == r_addr[26:SB+4]);
wire hit  = hit0 | hit1;
wire vict = ~(t0[TB] ^ t1[TB]);

reg    [3:0] dat_we;
reg          dat_way;
reg [SB+1:0] dat_wa, dat_ra;
reg   [31:0] dat_wd;
wire  [31:0] q0, q1;
genvar g;
generate for (g = 0; g < 4; g = g + 1) begin : lane
	(* ramstyle = "M10K, no_rw_check" *) reg [7:0] w0 [0:(4<<SB)-1];
	(* ramstyle = "M10K, no_rw_check" *) reg [7:0] w1 [0:(4<<SB)-1];
	reg [7:0] r0, r1;
	always @(posedge clk) begin
		if (dat_we[g] & ~dat_way) w0[dat_wa] <= dat_wd[8*g +: 8];
		r0 <= w0[dat_ra];
	end
	always @(posedge clk) begin
		if (dat_we[g] & dat_way) w1[dat_wa] <= dat_wd[8*g +: 8];
		r1 <= w1[dat_ra];
	end
	assign q0[8*g +: 8] = r0;
	assign q1[8*g +: 8] = r1;
end endgenerate
wire [31:0] dat_q = ((st == S_LOOK) ? hit1 : r_way) ? q1 : q0;

wire [1:0] n_next = n + 2'd1;
always @* case (st)
	S_IDLE:  dat_ra = u_addr[SB+3:2];
	S_LOOK:  dat_ra = {r_set, r_addr[3:2] + 2'd1};
	default: dat_ra = {r_set, adv ? n_next : n};
endcase

wire fill_beat = (st == S_FILL) & d_rbusy & d_valid & d_ce;
always @* begin
	dat_wa  = {r_set, r_addr[3:2]};
	dat_way = hit1;
	dat_wd  = r_wd;
	dat_we  = 4'd0;
	if (st == S_WLK) begin
		if (hit) dat_we = r_be;
	end else begin
		dat_wa[1:0] = d_word;
		dat_way = r_way;
		dat_wd  = d_rdata;
		if (fill_beat & r_cache) dat_we = 4'hF;
	end
end

// The tags' write port: dropped lines first. inv_a and inv_b come from the
// two owners of one bus, never together; inv_b waits a clock if they do.
reg        b_pend = 1'b0;
reg [23:4] b_addr;
wire          inv   = inv_a | inv_b | b_pend;
wire [SB-1:0] inv_i = inv_a ? inv_a_addr[SB+3:4] : b_pend ? b_addr[SB+3:4] : inv_b_addr[SB+3:4];
always @(posedge clk) begin
	if (inv_b & (inv_a | b_pend)) begin b_pend <= 1'b1; b_addr <= inv_b_addr; end
	else if (~inv_a) b_pend <= 1'b0;
end

wire miss_go = (st == S_MISS) & ~d_wbusy & ~d_req & ~wq_any;
always @* begin
	tag_we  = 2'b00;
	tag_wa  = r_set;
	tag_wd0 = {1'b0, EMPTY};
	tag_wd1 = {1'b0, EMPTY};
	if (st == S_CLR) begin
		tag_we = 2'b11; tag_wa = clr_n;
	end else if (inv) begin
		tag_we = 2'b11; tag_wa = inv_i;
	end else if (st == S_TAG) begin                    // nothing looks at the tags during a fill
		tag_we  = r_kill ? 2'b00 : r_way ? 2'b10 : 2'b01;
		tag_wd0 = { t1[TB], r_addr[26:SB+4]};
		tag_wd1 = {~t0[TB], r_addr[26:SB+4]};
	end
end

//---------------------------------------------------------------------------
always @(posedge clk) begin
	if (take & ~u_rw) wq[wq_w] <= {u_addr[26:2], u_be, u_wdata};
	if (~reset_n) begin
		st <= S_CLR; clr_n <= 0;
		u_valid <= 1'b0; u_last <= 1'b0;
		d_req <= 1'b0; d_wbusy <= 1'b0; d_rbusy <= 1'b0;
		wq_n <= 4'd0; wq_w <= 3'd0; wq_r <= 3'd0;
	end else begin
		if (u_valid & cpu_ce) begin u_valid <= 1'b0; u_last <= 1'b0; end

		// the bridge takes the request, and ends a write with one beat
		if (d_req & d_ready & d_ce) begin
			d_req <= 1'b0;
			if (d_rw) d_rbusy <= 1'b1;
		end
		if (d_wbusy & ~d_req & d_valid & d_ce) d_wbusy <= 1'b0;

		if (inv & (inv_i == r_set)) r_kill <= 1'b1;

		if (take & ~u_rw) wq_w <= wq_w + 3'd1;
		if (wq_pop) begin
			d_req <= 1'b1; d_rw <= 1'b0; d_burst <= 1'b0; d_wbusy <= 1'b1;
			d_addr <= {wq_q[60:36], 2'b00}; d_be <= wq_q[35:32]; d_wdata <= wq_q[31:0];
			wq_r <= wq_r + 3'd1;
		end
		wq_n <= wq_n + {3'd0, take & ~u_rw} - {3'd0, wq_pop};

		case (st)
		S_CLR: begin
			clr_n <= clr_n + 1'b1;
			if (&clr_n) st <= S_IDLE;
		end

		S_IDLE: if (take) begin
			r_addr  <= u_addr[26:2];
			r_burst <= u_burst;
			r_cache <= (u_addr[26:22] != 5'b00011);
			r_be    <= u_be;
			r_wd    <= u_wdata;
			r_first <= 1'b1;
			r_kill  <= 1'b0;
			if (u_rw) st <= S_LOOK;
			else begin
				u_valid <= 1'b1; u_last <= 1'b1; u_word <= u_addr[3:2];
				st <= S_WLK;
			end
		end

		S_WLK: st <= S_IDLE;

		S_LOOK: begin
			n     <= r_addr[3:2] + 2'd1;
			left  <= 2'd2;
			r_way <= hit ? hit1 : vict;
			if (hit) begin
				u_valid <= 1'b1;
				u_rdata <= dat_q;
				u_word  <= r_addr[3:2];
				u_last  <= ~r_burst;
				st <= r_burst ? S_HIT : S_IDLE;
			end else
				st <= S_MISS;
		end

		S_HIT: if (adv) begin
			u_valid <= 1'b1;
			u_rdata <= dat_q;
			u_word  <= n;
			u_last  <= (left == 2'd0);
			n    <= n_next;
			left <= left - 2'd1;
			if (left == 2'd0) st <= S_IDLE;
		end

		S_MISS: if (miss_go) begin
			d_req   <= 1'b1; d_rw <= 1'b1; d_burst <= r_cache | r_burst;
			d_addr  <= {r_addr, 2'b00}; d_be <= 4'hF;
			st <= S_FILL;
		end

		S_FILL: if (fill_beat) begin
			if (r_first | r_burst) begin
				u_valid <= 1'b1;
				u_rdata <= d_rdata;
				u_word  <= d_word;
				u_last  <= ~r_burst | d_last;
			end
			r_first <= 1'b0;
			if (d_last) begin
				d_rbusy <= 1'b0;
				st <= r_cache ? S_TAG : S_IDLE;
			end
		end

		S_TAG: if (~inv) st <= S_IDLE;
		endcase
	end
end

endmodule
