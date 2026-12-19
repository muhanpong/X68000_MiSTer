// x68k_video_window with X68030 (configuration delay in an MLAB ring)
// against the same file without it (ref_video_window, made by run.sh):
// config_out, window_out and valid equal every clock from the eighth on.
module tb;
    reg clk = 0, reset_n = 0;
    reg [95:0] cfg_in = 96'd0;
    wire [95:0] co_d, co_r;
    wire [51:0] wo_d, wo_r;
    wire v_d, v_r;
    x68k_video_window dut (.clk(clk), .reset_n(reset_n), .config_in(cfg_in),
        .config_out(co_d), .window_out(wo_d), .valid(v_d));
    ref_video_window ref0 (.clk(clk), .reset_n(reset_n), .config_in(cfg_in),
        .config_out(co_r), .window_out(wo_r), .valid(v_r));

    integer seed, clocks, n = 0, bad = 0, hold = 0, changes = 0;
    reg [31:0] s;
    function [31:0] rnd; input dummy; begin
        s = s ^ (s << 13); s = s ^ (s >> 17); s = s ^ (s << 5); rnd = s;
    end endfunction

    initial begin
        if (!$value$plusargs("seed=%d", seed)) seed = 1;
        if (!$value$plusargs("clocks=%d", clocks)) clocks = 1000000;
        s = seed * 32'h9E3779B9 + 1;
    end

    always #5 clk = ~clk;
    always @(negedge clk) begin
        n = n + 1;
        if (n >= 8 && (co_d !== co_r || wo_d !== wo_r || v_d !== v_r)) begin
            if (bad < 10) $display("clock %0d: config_out %h/%h window_out %h/%h valid %b/%b",
                n, co_d, co_r, wo_d, wo_r, v_d, v_r);
            bad = bad + 1;
        end
        // stimulus: configurations held 0 to 30 clocks (0: a new one every
        // clock), sometimes only a field or two changed; resets now and then
        if (hold == 0) begin
            case (rnd(0) % 4)
                0: cfg_in = {rnd(0), rnd(0), rnd(0)};
                1: cfg_in = cfg_in ^ (96'd1 << (rnd(0) % 96));
                2: cfg_in[rnd(0) % 88 +: 8] = rnd(0);
                default: cfg_in = {rnd(0), rnd(0), rnd(0)} & {rnd(0), rnd(0), rnd(0)};
            endcase
            changes = changes + 1;
            hold = (rnd(0) % 3 == 0) ? 0 : rnd(0) % 31;
        end else hold = hold - 1;
        reset_n = (rnd(0) % 500) != 0;
        if (n == clocks) begin
            if (bad == 0) $display("PASS: %0d clocks, %0d configuration changes", n, changes);
            else $display("FAIL: %0d mismatching clocks", bad);
            $finish;
        end
    end
endmodule
