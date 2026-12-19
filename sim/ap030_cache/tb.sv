// Lockstep bench for rtl/AP68030/ap030_cache.v: the cache as it is against
// the original flip-flop-tag version (git show of the vendored file, renamed
// ref_ap030_cache by run.sh), on random lookups, fills, write updates,
// invalidations, snoops and clears with a random clock enable. Every clock
// it compares lk_tag_hit, lk_hit, lk_line_empty and lk_data.
// plusargs: +seed=<n> +clocks=<n>
module tb;
parameter FC_BITS = 3;
reg clk = 0;
always #5 clk = ~clk;

reg         ce = 0, rst = 1;
reg  [31:0] lk_la = 0;  reg [2:0] lk_fc = 0;
reg         fi_we = 0;  reg [31:2] fi_addr = 0; reg [2:0] fi_fc = 0; reg [31:0] fi_data = 0;
reg         wr_we = 0;  reg [31:0] wr_la = 0;   reg [2:0] wr_fc = 0; reg [3:0] wr_be = 0; reg [31:0] wr_data = 0;
reg         wr_wa = 0, wr_allow_fill = 0;
reg         inv_we = 0; reg [31:0] inv_la = 0;
reg         inv_line = 0; reg [7:4] inv_line_idx = 0;
reg         snp_we = 0; reg [31:0] snp_la = 0;
reg         fw_start = 0; reg [7:4] fw_line = 0;
reg         clr_all = 0, clr_entry = 0; reg [7:2] clr_index = 0;

wire        th_r, h_r, e_r, th_c, h_c, e_c;
wire [31:0] d_r, d_c;

`define CACHE_PORTS .clk(clk), .ce(ce), .rst(rst), .lk_la(lk_la), .lk_fc(lk_fc), \
    .fi_we(fi_we), .fi_addr(fi_addr), .fi_fc(fi_fc), .fi_data(fi_data), \
    .wr_we(wr_we), .wr_la(wr_la), .wr_fc(wr_fc), .wr_be(wr_be), .wr_data(wr_data), \
    .wr_wa(wr_wa), .wr_allow_fill(wr_allow_fill), .inv_we(inv_we), .inv_la(inv_la), \
    .inv_line(inv_line), .inv_line_idx(inv_line_idx), .snp_we(snp_we), .snp_la(snp_la), \
    .fw_start(fw_start), .fw_line(fw_line), .clr_all(clr_all), .clr_entry(clr_entry), .clr_index(clr_index)

ref_ap030_cache #(.FC_BITS(FC_BITS)) u_ref(`CACHE_PORTS,
    .lk_tag_hit(th_r), .lk_hit(h_r), .lk_line_empty(e_r), .lk_data(d_r));
ap030_cache     #(.FC_BITS(FC_BITS)) u_new(`CACHE_PORTS,
    .lk_tag_hit(th_c), .lk_hit(h_c), .lk_line_empty(e_c), .lk_data(d_c));

integer seed = 1, clocks = 1000000, n = 0, bad = 0, hits = 0, thits = 0, fills = 0, allocs = 0;

// xorshift32 (Verilator's $random(seed) does not advance a seed variable)
reg [31:0] rs = 32'h2545f491;
function [31:0] rnd(input integer dummy);
    begin
        rs = rs ^ (rs << 13); rs = rs ^ (rs >> 17); rs = rs ^ (rs << 5);
        rnd = rs;
    end
endfunction

// a few tags and function codes, so lookups hit and lines are replaced
function [31:0] rnd_addr(input integer dummy);
    reg [31:0] a;
    begin
        a = rnd(0);
        a[31:8] = {20'h00ff0, 2'b00, a[9:8]} ^ ((rnd(0) & 7) == 0 ? a[31:8] : 24'd0);
        rnd_addr = a;
    end
endfunction

always @(posedge clk) begin
    n <= n + 1;
    if (!rst) begin
        if ({th_r, h_r, e_r, d_r} !== {th_c, h_c, e_c, d_c}) begin
            bad = bad + 1;
            if (bad <= 10)
                $display("MISMATCH @%0d: ref th=%b h=%b e=%b d=%h | new th=%b h=%b e=%b d=%h",
                    n, th_r, h_r, e_r, d_r, th_c, h_c, e_c, d_c);
        end
        if (h_r) hits = hits + 1;
        if (th_r) thits = thits + 1;
    end
    if (n >= clocks) begin
        $display("DONE clocks=%0d fills=%0d allocs=%0d tag_hits=%0d hits=%0d mismatches=%0d",
            n, fills, allocs, thits, hits, bad);
        $finish;
    end
end

integer r, dbg = 0;
initial begin
    if (!$value$plusargs("seed=%d", seed)) seed = 1;
    if (!$value$plusargs("clocks=%d", clocks)) clocks = 1000000;
    dbg = $test$plusargs("dbg");
    rs = rs ^ seed; repeat (8) r = rnd(0);
    repeat (5) @(negedge clk);
    rst = 0;
    forever begin
        @(negedge clk);
        r = rnd(0) & 255;
        ce = (r % 4) != 0 || (rnd(0) & 1);
        rst = ((rnd(0) & 32'hffff) == 0);
        lk_la = rnd_addr(0); lk_fc = rnd(0);
        // at most one of fill / write update in a clock (the memory subsystem's use)
        fi_we = 0; wr_we = 0;
        r = rnd(0) & 15;
        if (r < 4) begin
            fi_we = 1; fills = fills + 1;
            fi_addr = rnd_addr(0) >> 2; fi_fc = rnd(0); fi_data = rnd(0);
        end else if (r < 7) begin
            wr_we = 1;
            wr_la = rnd_addr(0); wr_fc = rnd(0); wr_data = rnd(0);
            wr_be = (rnd(0) & 1) ? 4'b1111 : rnd(0);
            if (wr_be == 4'b1111) allocs = allocs + 1;
        end
        wr_wa = rnd(0); wr_allow_fill = (rnd(0) & 3) != 0;
        inv_we = (rnd(0) & 31) == 0; inv_la = rnd_addr(0);
        inv_line = (rnd(0) & 63) == 0; inv_line_idx = rnd(0);
        snp_we = (rnd(0) & 15) == 0; snp_la = rnd_addr(0);
        fw_start = (rnd(0) & 7) == 0; fw_line = rnd(0);
        clr_all = (rnd(0) & 1023) == 0;
        clr_entry = (rnd(0) & 63) == 0; clr_index = rnd(0);
        if (dbg && n < 12)
            $display("n=%0d ce=%b lk=%h/%0d fi=%b %h/%0d wr=%b %h/%0d be=%b", n, ce, lk_la, lk_fc,
                fi_we, {fi_addr, 2'b00}, fi_fc, wr_we, wr_la, wr_fc, wr_be);
    end
end
endmodule
