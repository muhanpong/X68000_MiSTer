// ap030_cache_big against a memory that remembers: random lookups, fills,
// writes, snoops, aborted writes and bursts, and clears, with ce at random.
// A hit must give the last value written to its address (by the processor,
// or by another master that then snooped), and the tag and empty outputs
// must agree with it.  After a clear all of the memory is different.  It must also hit about as often as ap030_cache would
// with that many lines (counted, and printed).
module tb;
parameter LB = 6, FC_BITS = 3;
reg clk = 0; always #5 clk = ~clk;
integer seed = 1, n, N = 400000, errors = 0, looks = 0, hits = 0, could = 0;
reg ce = 0, rst = 1;
reg [31:0] lk_la = 0; reg [2:0] fc = 1;
wire th, h, em; wire [31:0] q;
reg fi_we = 0, wr_we = 0, inv_we = 0, inv_line = 0, snp_we = 0, fw_start = 0, clr_all = 0, clr_entry = 0;
reg [31:2] fi_addr = 0; reg [31:0] fi_data = 0, wr_la = 0, wr_data = 0, inv_la = 0, snp_la = 0; reg [3:0] wr_be = 0; reg wa = 1;
ap030_cache_big #(.LB(LB), .FC_BITS(FC_BITS)) dut (.clk(clk), .ce(ce), .rst(rst), .lk_la(lk_la), .lk_fc(fc), .lk_tag_hit(th), .lk_hit(h), .lk_line_empty(em), .lk_data(q),
	.fi_we(fi_we), .fi_addr(fi_addr), .fi_fc(fc), .fi_data(fi_data), .wr_we(wr_we), .wr_la(wr_la), .wr_fc(fc), .wr_be(wr_be), .wr_data(wr_data), .wr_wa(wa), .wr_allow_fill(1'b1),
	.inv_we(inv_we), .inv_la(inv_la), .inv_line(inv_line), .inv_line_idx(inv_la[LB+3:4]), .snp_we(snp_we), .snp_la(snp_la), .fw_start(fw_start), .fw_line(fi_addr[LB+3:4]),
	.clr_all(clr_all), .clr_entry(clr_entry));
// memory: 8 tags of a cache's size, longwords; and the same per function code is one memory
reg [31:0] mem [0:(32 << LB)-1];
// what a cache of this size could hold at most: line -> tag, valid
reg [31:0] mt [0:(1<<LB)-1]; reg [3:0] mv [0:(1<<LB)-1];
function [31:0] rnd; input integer x; rnd = $urandom; endfunction
function [31:0] raddr; input integer x; reg [31:0] a; begin   // few lines, eight tags, one of them often
	a = 0; a[LB+6:LB+4] = ($urandom % 4 == 0) ? $urandom : 3; a[LB+3:4] = ($urandom % 4 != 0) ? ($urandom % 3) * 5 : $urandom; a[3:0] = $urandom; raddr = a; end endfunction
function [LB+4:0] mi; input [31:0] a; mi = a[LB+6:2]; endfunction
task tick; begin
	ce = ($urandom % 3) != 0; #1; if (!ce) begin @(negedge clk); ce = 1; end @(negedge clk); end endtask
task idle; begin fi_we = 0; wr_we = 0; inv_we = 0; inv_line = 0; fw_start = 0; clr_all = 0; clr_entry = 0; end endtask
// another master, on any clock: writes memory, then the snoop pulse
integer gap = 0; reg snoop_on = 0;
always @(posedge clk) begin
	snp_we <= 0; if (gap != 0) gap <= gap - 1;
	else if (snoop_on && $urandom % 6 == 0) begin : other
		reg [31:0] a; a = raddr(0); mem[mi(a)] = $urandom; snp_la <= a; snp_we <= 1; gap <= 2; end
end
reg [31:0] a, exp; integer k, b; reg wash;
initial begin
	if ($value$plusargs("seed=%d", seed)) ; if ($value$plusargs("n=%d", N)) ;      // the seed itself: +verilator+seed+
	for (k = 0; k < (32 << LB); k = k + 1) mem[k] = $urandom;
	for (k = 0; k < (1 << LB); k = k + 1) mv[k] = 0;
	repeat (4) @(negedge clk); rst = 0; ce = 1; repeat ((1 << LB) + 8) @(negedge clk);
	for (n = 0; n < N; n = n + 1) begin
		idle; a = raddr(0); snoop_on = (n / 5000) % 2;
		case ($urandom % 16)
		0, 1: begin    // a store by the processor: memory at once (write-through), the cache the clock after
			wr_la = a; b = $urandom % 4; wr_be = (b < 2) ? 4'hF : 4'(1 + $urandom % 15); wr_data = $urandom; wa = ($urandom % 8 != 0); wr_we = 1;
			for (k = 0; k < 4; k = k + 1) if (wr_be[k]) mem[mi(a)][8*k +: 8] = wr_data[8*k +: 8];
			tick; wr_we = 0;
			if (wa && wr_be == 4'hF && !(mv[a[LB+3:4]] != 0 && mt[a[LB+3:4]] == a[31:LB+4])) begin mt[a[LB+3:4]] = a[31:LB+4]; mv[a[LB+3:4]] = 4'b1 << a[3:2]; end
			else if (wa && wr_be == 4'hF) mv[a[LB+3:4]][a[3:2]] = 1;
			else if (wa && !(mt[a[LB+3:4]] == a[31:LB+4])) mv[a[LB+3:4]][a[3:2]] = 0;
		end
		2: begin inv_la = a; if ($urandom % 2) inv_we = 1; else inv_line = 1; tick; idle; mv[a[LB+3:4]] = 0; end
		3: if ($urandom % 40 == 0) begin if ($urandom % 3) clr_all = 1; else clr_entry = 1; snoop_on = 0; tick; idle; for (k = 0; k < (1 << LB); k = k + 1) mv[k] = 0;
			for (k = 0; k < (32 << LB); k = k + 1) mem[k] = $urandom; end   // what a clear is for: other memory at the same addresses
		default: begin // a load: a miss fills the entry or the line, its data read some clocks before
			lk_la = a; ce = 1; #1;
			looks = looks + 1; if (mv[a[LB+3:4]][a[3:2]] && mt[a[LB+3:4]] == a[31:LB+4]) could = could + 1;
			if (h) begin
				hits = hits + 1; exp = mem[mi(a)]; wash = snp_we && snp_la[LB+3:4] == a[LB+3:4];   // named in this very clock: old or new
				if (!th || em) begin $display("%0t: hit with tag %0d empty %0d", $time, th, em); errors = errors + 1; end
				@(posedge clk); #1; if (q !== exp && !wash) begin $display("%0t: %08x is %08x, not %08x", $time, a, q, exp); errors = errors + 1; end
				@(negedge clk);
			end else begin : fill
				reg [31:0] got [0:3]; reg brst; integer w;
				@(negedge clk); brst = $urandom % 2; fi_addr = a[31:2]; fw_start = 1; ce = 1; @(posedge clk); for (w = 0; w < 4; w = w + 1) begin got[w] = mem[mi({a[31:4], 2'(w), 2'b0})]; end
				@(negedge clk); fw_start = 0; repeat ($urandom % 6) @(negedge clk);
				for (w = 0; w < (brst ? 4 : 1); w = w + 1) begin
					fi_addr = {a[31:4], 2'(a[3:2] + w)}; fi_data = got[fi_addr[3:2]]; fi_we = 1; tick; fi_we = 0; if ($urandom % 4 == 0) tick;
					if (mv[a[LB+3:4]] != 0 && mt[a[LB+3:4]] == a[31:LB+4]) mv[a[LB+3:4]][fi_addr[3:2]] = 1; else begin mt[a[LB+3:4]] = a[31:LB+4]; mv[a[LB+3:4]] = 4'b1 << fi_addr[3:2]; end
				end
				tick;
			end
		end
		endcase
		if (errors > 5) begin $display("FAIL"); $finish; end
	end
	$display("LB %0d, seed %0d: %0d loads, %0d hits (a cache nobody snoops: %0d), %0d errors: %s", LB, seed, looks, hits, could, errors, errors ? "FAIL" : "PASS"); $finish;
end
endmodule
