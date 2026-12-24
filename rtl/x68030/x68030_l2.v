//--------------------------------------------------------------------------//
// x68030_l2: a second-level cache between the AP68030's native port and    //
// the bridge's own native-port requests (x68030_cpu, FAST).                //
//                                                                          //
// 16 KB, direct mapped, 16-byte lines, for main RAM ($000000-$BFFFFF) and  //
// the memory above 16 MB ($01000000-$07FFFFFF, x68030_xmem); the rest of   //
// what the native port carries (ROM reads) passes through.                 //
//                                                                          //
// * A read that hits is answered from the third clock after it is taken,   //
//   a longword a clock, without the X68000 bus or the memory controller.   //
// * A read that misses fetches its whole line, the longword asked for      //
//   first; the processor gets its data as it arrives.                      //
// * Writes go through. They change a line that is held, never bring one    //
//   in, and are answered at once: the bridge does the one write that can   //
//   be pending before any other cycle (read misses wait for it here, and   //
//   X68000 bus cycles in the bridge), so nothing can see them out of       //
//   order.                                                                 //
// * What else writes main RAM drops the line it hits: the DMAC (inv_a) and //
//   the processor's own cycles on the X68000 bus (inv_b).                  //
//                                                                          //
// It holds nothing that main RAM does not, so CACR and cache inhibited     //
// pages do not concern it. A reset empties it (1,024 clocks; reads and     //
// writes wait).                                                            //
//--------------------------------------------------------------------------//

module x68030_l2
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

// A line's tag is A26-A14; $C00000-$FFFFFF is never cached, and its last
// tag marks an empty line.
localparam [12:0] EMPTY = 13'h03FF;

localparam S_CLR  = 3'd0,   // emptying the tags
           S_IDLE = 3'd1,
           S_LOOK = 3'd2,   // read: tag and first longword are out of the RAMs
           S_HIT  = 3'd3,   // read: the other longwords of a burst
           S_WLK  = 3'd4,   // write: the tag is out of the RAM
           S_MISS = 3'd5,   // read: waiting for a pending write to finish
           S_FILL = 3'd6,   // read: longwords from the bridge
           S_TAG  = 3'd7;   // the line is complete

reg  [2:0] st = S_CLR;
reg  [9:0] clr_n = 10'd0;
reg [26:2] r_addr;
reg        r_burst, r_cache, r_first, r_kill;
reg  [3:0] r_be;
reg [31:0] r_wd;
reg  [1:0] n, left;          // S_HIT: the longword at the RAM's output, how many after it
reg        d_wbusy;          // a write is with the bridge
reg        d_rbusy;          // the fill has been taken by the bridge

wire adv  = ~u_valid | cpu_ce;       // the output register is free at this edge
wire take = u_req & u_ready & cpu_ce;
assign u_ready = (st == S_IDLE) & (u_rw | ~d_wbusy);
assign d_ce    = adv;

//---------------------------------------------------------------------------
// tags and data: one read port, one write port each
//---------------------------------------------------------------------------
reg         tag_we;
reg   [9:0] tag_wa;
reg  [12:0] tag_wd, tag_q;
(* ramstyle = "M10K" *) reg [12:0] tag [0:1023];

reg   [3:0] dat_we;
reg  [11:0] dat_wa, dat_ra;
reg  [31:0] dat_wd;
reg   [7:0] q3, q2, q1, q0;
(* ramstyle = "M10K, no_rw_check" *) reg [7:0] dat3 [0:4095];
(* ramstyle = "M10K, no_rw_check" *) reg [7:0] dat2 [0:4095];
(* ramstyle = "M10K, no_rw_check" *) reg [7:0] dat1 [0:4095];
(* ramstyle = "M10K, no_rw_check" *) reg [7:0] dat0 [0:4095];
wire [31:0] dat_q = {q3, q2, q1, q0};

always @(posedge clk) begin
	if (tag_we) tag[tag_wa] <= tag_wd;
	tag_q <= tag[(st == S_IDLE) ? u_addr[13:4] : r_addr[13:4]];
end
always @(posedge clk) begin if (dat_we[3]) dat3[dat_wa] <= dat_wd[31:24]; q3 <= dat3[dat_ra]; end
always @(posedge clk) begin if (dat_we[2]) dat2[dat_wa] <= dat_wd[23:16]; q2 <= dat2[dat_ra]; end
always @(posedge clk) begin if (dat_we[1]) dat1[dat_wa] <= dat_wd[15:8];  q1 <= dat1[dat_ra]; end
always @(posedge clk) begin if (dat_we[0]) dat0[dat_wa] <= dat_wd[7:0];   q0 <= dat0[dat_ra]; end

wire hit = r_cache & (tag_q == r_addr[26:14]);

wire [1:0] n_next = n + 2'd1;
always @* case (st)
	S_IDLE:  dat_ra = u_addr[13:2];
	S_LOOK:  dat_ra = {r_addr[13:4], r_addr[3:2] + 2'd1};
	default: dat_ra = {r_addr[13:4], adv ? n_next : n};
endcase

wire fill_beat = (st == S_FILL) & d_rbusy & d_valid & d_ce;
always @* begin
	dat_wa = {r_addr[13:4], r_addr[3:2]};
	dat_wd = r_wd;
	dat_we = 4'd0;
	if (st == S_WLK) begin
		if (hit) dat_we = r_be;
	end else begin
		dat_wa[1:0] = d_word;
		dat_wd = d_rdata;
		if (fill_beat & r_cache) dat_we = 4'hF;
	end
end

// The tag's write port: dropped lines first. inv_a and inv_b come from the
// two owners of one bus, never together; inv_b waits a clock if they do.
reg        b_pend = 1'b0;
reg [23:4] b_addr;
wire        inv   = inv_a | inv_b | b_pend;
wire [13:4] inv_i = inv_a ? inv_a_addr[13:4] : b_pend ? b_addr[13:4] : inv_b_addr[13:4];
always @(posedge clk) begin
	if (inv_b & (inv_a | b_pend)) begin b_pend <= 1'b1; b_addr <= inv_b_addr; end
	else if (~inv_a) b_pend <= 1'b0;
end

wire miss_go = (st == S_MISS) & ~d_wbusy & ~d_req;
always @* begin
	tag_we = 1'b0;
	tag_wa = r_addr[13:4];
	tag_wd = EMPTY;
	if (st == S_CLR) begin
		tag_we = 1'b1; tag_wa = clr_n;
	end else if (inv) begin
		tag_we = 1'b1; tag_wa = inv_i;
	end else if (st == S_TAG) begin                    // nothing looks at the tag during a fill
		tag_we = ~r_kill; tag_wd = r_addr[26:14];
	end
end

//---------------------------------------------------------------------------
always @(posedge clk) begin
	if (~reset_n) begin
		st <= S_CLR; clr_n <= 10'd0;
		u_valid <= 1'b0; u_last <= 1'b0;
		d_req <= 1'b0; d_wbusy <= 1'b0; d_rbusy <= 1'b0;
	end else begin
		if (u_valid & cpu_ce) begin u_valid <= 1'b0; u_last <= 1'b0; end

		// the bridge takes the request, and ends a write with one beat
		if (d_req & d_ready & d_ce) begin
			d_req <= 1'b0;
			if (d_rw) d_rbusy <= 1'b1;
		end
		if (d_wbusy & ~d_req & d_valid & d_ce) d_wbusy <= 1'b0;

		if (inv & (inv_i == r_addr[13:4])) r_kill <= 1'b1;

		case (st)
		S_CLR: begin
			clr_n <= clr_n + 10'd1;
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
				d_req   <= 1'b1; d_rw <= 1'b0; d_burst <= 1'b0; d_wbusy <= 1'b1;
				d_addr  <= u_addr; d_be <= u_be; d_wdata <= u_wdata;
				st <= S_WLK;
			end
		end

		S_WLK: st <= S_IDLE;

		S_LOOK: begin
			n    <= r_addr[3:2] + 2'd1;
			left <= 2'd2;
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
