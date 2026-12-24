// SPDX-License-Identifier: GPL-3.0-or-later
// x68030_xmem on tvram_ddr's xm port, as in the X68030MMU build. Checks the
// data read, and measures how long xm_dout has been still when x68030_xmem
// takes it and how long it stays so afterwards: X68030.sdc rests on that.
`timescale 1ps/1ps
module tb;
integer ops = 20000, seed = 1;
reg rclk = 0, clk = 0;
always begin #6250 rclk = 1; clk = ~clk; #6250 rclk = 0; end    // 80 MHz and 40 MHz, edges together
reg reset_n = 0;

reg         req = 0, rw = 0, burst = 0, ce = 0;
reg  [26:0] addr = 0;
reg   [3:0] be = 0;
reg  [31:0] wdata = 0;
wire        ready, valid, last;
wire  [1:0] word;
wire [31:0] rdata;
wire        x_rd, x_we, x_done;
wire [28:0] x_addr;
wire [63:0] x_din;
wire  [7:0] x_be;
wire [127:0] x_dout;
x68030_xmem dut(.clk(clk), .reset_n(reset_n), .req(req), .rw(rw), .burst(burst), .addr(addr), .be(be), .wdata(wdata), .ce(ce),
	.ready(ready), .valid(valid), .last(last), .word(word), .rdata(rdata),
	.x_rd(x_rd), .x_we(x_we), .x_addr(x_addr), .x_din(x_din), .x_be(x_be), .x_dout(x_dout), .x_done(x_done));

wire  [7:0] bc;
wire [28:0] da;
wire [63:0] dd;
wire  [7:0] db;
wire        dr, dw;
reg  [63:0] dq = 0;
reg         dv = 0, busy = 0;
tvram_ddr #(.DOUT_REG(1)) port(.rclk(rclk), .vclk(rclk), .ram_ce(1'b1), .rst_n(reset_n),
	.cpu_rd(1'b0), .cpu_wr(2'b00), .cpu_rmw(2'b00), .cpy_req(1'b0), .t0_rd(1'b0), .t1_rd(1'b0), .nic_rd(1'b0), .nic_we(1'b0),
	.xm_addr(x_addr), .xm_rd(x_rd), .xm_we(x_we), .xm_din(x_din), .xm_be(x_be), .xm_dout(x_dout), .xm_done(x_done),
	.DDRAM_BURSTCNT(bc), .DDRAM_ADDR(da), .DDRAM_DIN(dd), .DDRAM_BE(db), .DDRAM_RD(dr), .DDRAM_WE(dw),
	.DDRAM_DOUT(dq), .DDRAM_DOUT_READY(dv), .DDRAM_BUSY(busy));

// DDR3: random busy, latency from none, gaps between beats
reg [63:0] ddr [0:4095];
reg [11:0] pa; integer left = 0, lat = 0;
always @(posedge rclk) begin
	busy <= $urandom % 4 == 0; dv <= 0; dq <= {$urandom, $urandom};
	if (left != 0) begin
		if (lat != 0) lat <= lat - 1;
		else if ($urandom % 3 != 0) begin dv <= 1; dq <= ddr[pa]; pa <= pa + 1; left <= left - 1; end
	end
	if (dr && !busy) begin pa <= da[11:0]; left <= bc; lat <= $urandom % 12; end
	if (dw && !busy) for (int k = 0; k < 8; k++) if (db[k]) ddr[da[11:0]][8*k +: 8] <= dd[8*k +: 8];
end

// still before, still after
longint changed = 0, taken = 0, before_min = 1 << 40, after_min = 1 << 40; integer takes = 0;
always @(x_dout) begin
	if (taken != 0 && $time - taken < after_min) after_min = $time - taken;
	changed = $time;
end
always @(posedge clk) if (reset_n && dut.st == 2'd2 && (~valid | ce)) begin
	if ($time - changed < before_min) before_min = $time - changed;
	taken = $time; takes++;
end

reg [31:0] mem [0:8191];
integer errors = 0, beats;
initial begin
	void'($value$plusargs("ops=%d", ops)); void'($value$plusargs("seed=%d", seed)); void'($urandom(seed));
	for (int i = 0; i < 4096; i++) begin ddr[i] = {$urandom, $urandom}; mem[2*i] = ddr[i][31:0]; mem[2*i+1] = ddr[i][63:32]; end
	repeat (300) @(posedge clk); reset_n <= 1; repeat (3000) @(posedge clk);
	// inputs change on the falling edge; what the next rising edge will do is
	// known a moment later
	for (int o = 0; o < ops; o++) begin
		automatic reg [12:0] a = $urandom; automatic reg r = $urandom % 3 != 0; automatic reg [31:0] w = $urandom; automatic bit done = 0;
		@(negedge clk);
		req = 1; rw = r; burst = $urandom; addr = {12'h100, a, 2'b00}; be = $urandom; wdata = w; ce = $urandom; #1;
		while (!(ready && ce)) begin @(negedge clk); ce = $urandom; #1; end
		if (!r) for (int k = 0; k < 4; k++) if (be[k]) mem[a][8*k +: 8] = w[8*k +: 8];
		beats = 0;
		while (!done) begin
			@(negedge clk); req = 0; ce = $urandom; #1;
			if (valid && ce) begin
				if (r && rdata !== mem[{a[12:2], word}]) begin errors++; if (errors < 5) $display("ERROR %h word %0d: %h, not %h", a, word, rdata, mem[{a[12:2], word}]); end
				beats++; done = last;
			end
		end
		if (beats != (r && burst ? 4 : 1)) begin errors++; $display("ERROR %0d beats", beats); end
	end
	$display("%0d requests, %0d longwords taken; xm_dout still for %0d ps before and %0d ps after at the least; errors=%0d", ops, takes, before_min, after_min, errors);
	if (errors == 0 && takes > 0 && before_min >= 25000 && after_min >= 25000) $display("PASS"); else $display("FAIL");
	$finish;
end
initial begin #400ms $display("TIMEOUT"); $finish; end
endmodule
// the video line buffers, not used here
module CACHEMEMWN #(parameter awidth = 8, parameter ramtype = "AUTO") (input [15:0] data, input [awidth-1:0] rdaddress, input rdclock, input [awidth-1:0] wraddress, input wrclock, input wren, output [15:0] q);
assign q = 16'd0;
endmodule
