//--------------------------------------------------------------------------//
// AP68030 - MC68030 compatible CPU                                         //
//                                                                          //
// ap030_cache_big.v - ap030_cache with more lines (X68030MMU build)        //
//                                                                          //
// 1 << LB lines of four longword entries, direct mapped, with the ports    //
// and the rules of ap030_cache.  Larger than the MC68030's 16 lines, so    //
// what differs is only what is still held: never more than the last write  //
// to an address by the processor or a snooped master.                      //
//                                                                          //
// Tag, the four valid bits and a generation number of a line are one word  //
// of an MLAB read asynchronously.  A line counts only while its number is  //
// the current one, so clearing the cache is counting up; when the count    //
// comes round every line is written empty, and nothing hits until that is  //
// done.                                                                    //
//                                                                          //
// * clr_entry clears the whole cache: the entries that share CAAR's index  //
//   on the MC68030 are spread over many lines here.                        //
// * snoops, aborted writes and aborted bursts empty the whole line.        //
//--------------------------------------------------------------------------//

module ap030_cache_big
#(
	parameter LB = 6,            // lines: 1 << LB (5 to 8: the index stays below the page size)
	parameter FC_BITS = 3        // 1: compare FC2 only (instruction cache)
)
(
	input             clk,
	input             ce,
	input             rst,

	// lookup: combinational hit on the presented address
	input      [31:0] lk_la,
	input       [2:0] lk_fc,
	output            lk_tag_hit,
	output            lk_hit,
	output            lk_line_empty,
	output reg [31:0] lk_data,      // entry contents, one clock after the lookup

	// fill
	input             fi_we,
	input      [31:2] fi_addr,
	input       [2:0] fi_fc,
	input      [31:0] fi_data,

	// write update (data cache)
	input             wr_we,
	input      [31:0] wr_la,
	input       [2:0] wr_fc,
	input       [3:0] wr_be,
	input      [31:0] wr_data,
	input             wr_wa,
	input             wr_allow_fill,
	input             inv_we,
	input      [31:0] inv_la,
	input             inv_line,
	input    [LB+3:4] inv_line_idx,
	input             snp_we,       // on any clock
	input      [31:0] snp_la,
	input             fw_start,
	input    [LB+3:4] fw_line,

	input             clr_all,
	input             clr_entry
);

localparam NL = 1 << LB;
localparam TW = 28 - LB + FC_BITS;   // tag: A31 down to A(LB+4), and the FC bits
localparam GW = 8;                   // generation number
localparam W  = GW + 4 + TW;

// Lookup, write update and fill are mutually exclusive in time (as in
// ap030_cache): one read port and one comparator.
wire [LB-1:0]      idx = fi_we ? fi_addr[LB+3:4]     : wr_we ? wr_la[LB+3:4]        : lk_la[LB+3:4];
wire [27-LB:0]     cla = fi_we ? fi_addr[31:LB+4]    : wr_we ? wr_la[31:LB+4]       : lk_la[31:LB+4];
wire [FC_BITS-1:0] cfc = fi_we ? fi_fc[2 -: FC_BITS] : wr_we ? wr_fc[2 -: FC_BITS]  : lk_fc[2 -: FC_BITS];
wire [1:0]         ent = fi_we ? fi_addr[3:2]        : wr_we ? wr_la[3:2]           : lk_la[3:2];

(* ramstyle = "MLAB, no_rw_check" *) reg [W-1:0] line [0:NL-1];
reg  [GW-1:0] gen = 0;
reg           sweep = 1'b1;          // writing every line empty; nothing hits
reg  [LB-1:0] sw_i = 0;

// A line is written one clock after it is worked out (an MLAB read of the
// word being written is undefined) and read from here until then.
reg           pend = 1'b0;
reg  [LB-1:0] pend_idx;
reg  [W-1:0]  pend_w;
// lines to empty, two at most: held until the write port is free, and taken
// as empty meanwhile.  A third (not expected) empties the whole cache.
reg           kill = 1'b0, kill2 = 1'b0;
reg  [LB-1:0] kill_idx, kill2_idx;

wire [W-1:0]  rd   = (pend && pend_idx == idx) ? pend_w : line[idx];
wire          live = !sweep && (rd[W-1 -: GW] == gen) && !(kill && kill_idx == idx) && !(kill2 && kill2_idx == idx);
wire [3:0]    v    = live ? rd[TW +: 4] : 4'd0;
wire          hit_t = live && (rd[TW-1:0] == {cla, cfc});

assign lk_tag_hit    = hit_t;
assign lk_hit        = hit_t && v[ent];
assign lk_line_empty = (v == 4'd0);

// data array, as in ap030_cache
(* ramstyle = "M10K, no_rw_check" *) reg [7:0] d0 [0:4*NL-1];
(* ramstyle = "M10K, no_rw_check" *) reg [7:0] d1 [0:4*NL-1];
(* ramstyle = "M10K, no_rw_check" *) reg [7:0] d2 [0:4*NL-1];
(* ramstyle = "M10K, no_rw_check" *) reg [7:0] d3 [0:4*NL-1];
wire [LB+1:0] rd_a = lk_la[LB+3:2];
always @(posedge clk) if (ce) lk_data <= {d0[rd_a], d1[rd_a], d2[rd_a], d3[rd_a]};

// write-side decisions (UM 6.1.2.1, ap030_cache)
wire wr_hit   = hit_t && v[ent];
wire wr_long  = (wr_be == 4'b1111);
wire wr_may   = wr_wa && wr_allow_fill;
wire wr_store = wr_we && (wr_hit || (wr_may && (wr_long || hit_t)));
wire wr_alloc = wr_we && !wr_hit && wr_may && wr_long;
wire wr_kill  = wr_we && !wr_hit && wr_may && !wr_long;

// snoops that name an entry of the line being read, from the clock the read
// is accepted until its fills are written: that fill is not kept
reg [LB+3:4] fw_la = 0;
reg    [3:0] fw_snp = 4'd0;
wire         fw_new = ce && fw_start;
always @(posedge clk) begin
	if (rst || fw_new) fw_snp <= 4'd0;
	if (fw_new) fw_la <= fw_line;
	if (snp_we && (snp_la[LB+3:4] == (fw_new ? fw_line : fw_la))) fw_snp[snp_la[3:2]] <= 1'b1;
end
wire fi_snooped = fw_snp[fi_addr[3:2]] && (fi_addr[LB+3:4] == fw_la);

// the line's next contents
wire [3:0]    bit1  = 4'b0001 << ent;
wire          newt  = !hit_t && (fi_we || wr_alloc);
wire [3:0]    v_old = newt ? 4'd0 : v;
wire [3:0]    v_new = (wr_kill || (fi_we && fi_snooped)) ? (v_old & ~bit1) : (v_old | bit1);
wire [TW-1:0] t_new = newt ? {cla, cfc} : rd[TW-1:0];
wire          upd   = ce && (fi_we || wr_alloc || wr_kill) && !rst && !clr_all && !clr_entry;

// a snoop comes on any clock, the others with the processor's
wire          k_own = ce && (inv_we || inv_line);
wire [LB-1:0] k_oi  = inv_we ? inv_la[LB+3:4] : inv_line_idx;

wire          wp    = pend || kill || sweep;
wire [LB-1:0] wp_a  = pend ? pend_idx : kill ? kill_idx : sw_i;
wire [W-1:0]  wp_d  = pend ? pend_w : {W{1'b0}};
always @(posedge clk) begin : lines
	reg kv, k2v, over;
	reg [LB-1:0] ki, k2i;
	if (wp) line[wp_a] <= wp_d;

	pend <= upd;
	if (upd) begin pend_idx <= idx; pend_w <= {gen, v_new, t_new}; end

	kv = kill; ki = kill_idx; k2v = kill2; k2i = kill2_idx; over = 1'b0;
	if (kv && !pend) begin kv = k2v; ki = k2i; k2v = 1'b0; end        // done in this clock
	if (snp_we) begin
		if (!kv) begin kv = 1'b1; ki = snp_la[LB+3:4]; end
		else if (!k2v) begin k2v = 1'b1; k2i = snp_la[LB+3:4]; end
		else over = 1'b1;
	end
	if (k_own) begin
		if (!kv) begin kv = 1'b1; ki = k_oi; end
		else if (!k2v) begin k2v = 1'b1; k2i = k_oi; end
		else over = 1'b1;
	end
	kill <= kv; kill_idx <= ki; kill2 <= k2v; kill2_idx <= k2i;

	if (rst) begin gen <= 0; sweep <= 1'b1; sw_i <= 0; end
	else if ((ce && (clr_all || clr_entry)) || over) begin
		gen <= gen + 1'b1;
		if (&gen || sweep) begin sweep <= 1'b1; sw_i <= 0; end
	end else if (sweep && !pend && !kill) begin
		sw_i <= sw_i + 1'b1;
		if (&sw_i) sweep <= 1'b0;
	end
end

wire [LB+1:0] ram_wa = fi_we ? fi_addr[LB+3:2] : wr_la[LB+3:2];
wire [31:0]   ram_wd = fi_we ? fi_data : wr_data;
wire [3:0]    ram_be = fi_we ? 4'b1111 : (wr_store ? wr_be : 4'b0000);
always @(posedge clk) if (ce) begin
	if (ram_be[3]) d0[ram_wa] <= ram_wd[31:24];
	if (ram_be[2]) d1[ram_wa] <= ram_wd[23:16];
	if (ram_be[1]) d2[ram_wa] <= ram_wd[15:8];
	if (ram_be[0]) d3[ram_wa] <= ram_wd[7:0];
end

integer k;
initial begin
	for (k = 0; k < NL; k = k + 1) line[k] = {W{1'b0}};
	for (k = 0; k < 4*NL; k = k + 1) begin d0[k] = 8'd0; d1[k] = 8'd0; d2[k] = 8'd0; d3[k] = 8'd0; end
end

endmodule
