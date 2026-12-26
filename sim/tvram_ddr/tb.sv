// tvram_ddr against a reference memory, with DOUT_REG 0 (upstream) or 1
// (X68030: DDR read data through one register). A DDR model with random
// waitrequest, read latency and gaps between beats answers the module's
// requests. CPU reads, writes, read-modify-writes, plane copies and video
// line fills run in random order (with X68030_NIC defined, the network card's
// client reads and writes its own area at the same time, from a 40 MHz clock,
// and is checked too); every CPU read and every word of a filled
// video line is checked against the reference. While a video line is held,
// CPU writes and copies into it must invalidate it and the refill must bring
// the new data.
//
// With LATE defined, what the module is asked arrives as the timing constraints
// allow (up to two rclk): at the first rclk edge after a change each bit is
// still the old one or already the new one, at random; at the second it is new.
`timescale 1ns/1ps

module CACHEMEMWN #(parameter awidth = 8, parameter ramtype = "AUTO") (
	input  logic [15:0]       data,
	input  logic [awidth-1:0] rdaddress,
	input  logic              rdclock,
	input  logic [awidth-1:0] wraddress,
	input  logic              wrclock,
	input  logic              wren,
	output logic [15:0]       q
);
	logic [15:0] mem [0:(1<<awidth)-1];
	logic [awidth-1:0] ra;
	always_ff @(posedge wrclock) if (wren) mem[wraddress] <= data;
	always_ff @(posedge rdclock) ra <= rdaddress;
	assign q = mem[ra];
endmodule

module tb;
	parameter DOUT_REG = 0;

	logic rclk = 0, vclk = 0;
	always #6.25 rclk = ~rclk;
	always #4.65 vclk = ~vclk;

	logic        rst_n = 0;
	logic [17:0] cpu_addr = 0;
	logic [15:0] cpu_wdat = 0;
	logic        cpu_rd = 0;
	logic [1:0]  cpu_wr = 0, cpu_rmw = 0;
	logic [15:0] cpu_rmwmask = 0;
	logic [15:0] cpu_rdat;
	logic        cpu_ack;
	logic [16:0] cpy_src = 0, cpy_dst = 0;
	logic [3:0]  cpy_plane = 0;
	logic        cpy_req = 0, cpy_ack;
	logic [21:0] t0_addr = 0, t1_addr = 0;
	logic        t0_rd = 0, t1_rd = 0;
	logic [15:0] t0_rdat0, t0_rdat1, t0_rdat2, t0_rdat3;
	logic [15:0] t1_rdat0, t1_rdat1, t1_rdat2, t1_rdat3;
	logic        DDRAM_CLK;
	logic [7:0]  DDRAM_BURSTCNT;
	logic [28:0] DDRAM_ADDR;
	logic [63:0] DDRAM_DIN;
	logic [7:0]  DDRAM_BE;
	logic        DDRAM_RD, DDRAM_WE;
	logic [63:0] DDRAM_DOUT = 0;
	logic        DDRAM_DOUT_READY = 0;
	logic        DDRAM_BUSY = 1;

	logic [28:0] nic_addr = 0;
	logic        nic_rd = 0, nic_we = 0, nic_done;
	logic [63:0] nic_din = 0, nic_dout;
	logic [7:0]  nic_be = 0;

	// what the module sees of what it is asked
	localparam NQ = 18+16+1+2+2+16 + 17+17+4+1 + 17+17 + 29+1+1+64+8;
	wire  [NQ-1:0] asked = {cpu_addr, cpu_wdat, cpu_rd, cpu_wr, cpu_rmw, cpu_rmwmask, cpy_src, cpy_dst, cpy_plane, cpy_req,
	                        t0_addr[21:6], t0_rd, t1_addr[21:6], t1_rd, nic_addr, nic_rd, nic_we, nic_din, nic_be};
	logic [NQ-1:0] seen = '0;
`ifdef LATE
	logic [NQ-1:0] prior = '0, coin;
	always @(negedge rclk) begin
		for (int i = 0; i < NQ; i++) coin[i] = 1'($urandom);
		seen = asked ^ ((asked ^ prior) & coin); prior = asked;
	end
`else
	always_comb seen = asked;
`endif
	wire [17:0] q_addr; wire [15:0] q_wdat, q_mask, q_t0, q_t1; wire [1:0] q_wr, q_rmw; wire q_rd, q_creq, q_t0r, q_t1r, q_nrd, q_nwe;
	wire [16:0] q_src, q_dst; wire [3:0] q_plane; wire [28:0] q_naddr; wire [63:0] q_ndin; wire [7:0] q_nbe;
	assign {q_addr, q_wdat, q_rd, q_wr, q_rmw, q_mask, q_src, q_dst, q_plane, q_creq, q_t0, q_t0r, q_t1, q_t1r, q_naddr, q_nrd, q_nwe, q_ndin, q_nbe} = seen;

	tvram_ddr #(.DOUT_REG(DOUT_REG)) dut (
		.rclk(rclk), .vclk(vclk), .ram_ce(1'b1), .rst_n(rst_n),
		.cpu_addr(q_addr), .cpu_wdat(q_wdat), .cpu_rd(q_rd), .cpu_wr(q_wr),
		.cpu_rmw(q_rmw), .cpu_rmwmask(q_mask), .cpu_rdat(cpu_rdat), .cpu_ack(cpu_ack),
		.cpy_src(q_src), .cpy_dst(q_dst), .cpy_plane(q_plane), .cpy_req(q_creq), .cpy_ack(cpy_ack),
		.t0_addr({q_t0, t0_addr[5:0]}), .t0_rd(q_t0r), .t0_rdat0(t0_rdat0), .t0_rdat1(t0_rdat1), .t0_rdat2(t0_rdat2), .t0_rdat3(t0_rdat3),
		.t1_addr({q_t1, t1_addr[5:0]}), .t1_rd(q_t1r), .t1_rdat0(t1_rdat0), .t1_rdat1(t1_rdat1), .t1_rdat2(t1_rdat2), .t1_rdat3(t1_rdat3),
		.nic_addr(q_naddr), .nic_rd(q_nrd), .nic_we(q_nwe), .nic_din(q_ndin), .nic_be(q_nbe), .nic_dout(nic_dout), .nic_done(nic_done),
		.DDRAM_CLK(DDRAM_CLK), .DDRAM_BURSTCNT(DDRAM_BURSTCNT), .DDRAM_ADDR(DDRAM_ADDR), .DDRAM_DIN(DDRAM_DIN),
		.DDRAM_BE(DDRAM_BE), .DDRAM_RD(DDRAM_RD), .DDRAM_WE(DDRAM_WE), .DDRAM_DOUT(DDRAM_DOUT),
		.DDRAM_DOUT_READY(DDRAM_DOUT_READY), .DDRAM_BUSY(DDRAM_BUSY));

	// ---------------------------------------------------------------- random
	logic [63:0] rs_tb, rs_ddr;
	// (xorshift; the state is updated in place: Verilator 5.020 drops the
	// write-back of an inout function argument in timed processes)
	function automatic logic [63:0] xs_tb();
		rs_tb = rs_tb ^ (rs_tb << 13); rs_tb = rs_tb ^ (rs_tb >> 7); rs_tb = rs_tb ^ (rs_tb << 17);
		return rs_tb;
	endfunction
	function automatic logic [63:0] xs_ddr();
		rs_ddr = rs_ddr ^ (rs_ddr << 13); rs_ddr = rs_ddr ^ (rs_ddr >> 7); rs_ddr = rs_ddr ^ (rs_ddr << 17);
		return rs_ddr;
	endfunction
	function automatic int unsigned rnd(int unsigned n);   // 0 .. n-1
		logic [63:0] v;
		v = xs_tb(); return int'(v[47:16] % n);
	endfunction

	// ------------------------------------------------------ memories (64-bit)
	logic [63:0] ddr [0:65535];      // the DDR model's
	logic [63:0] ref_m [0:65535];    // what it must hold

	function automatic logic [63:0] merge(logic [63:0] old, logic [63:0] nw, logic [7:0] be);
		for (int b = 0; b < 8; b++) if (be[b]) old[b*8 +: 8] = nw[b*8 +: 8];
		return old;
	endfunction

	// ----------------------------------------------------------- DDR model
	// one read burst outstanding at a time (the module never issues more)
	int unsigned rd_left = 0, rd_wait = 0;
	logic [15:0] rd_ptr;
	logic        rd_nic = 0;
	logic [63:0] nicm [0:2047];      // the network card's shared area
	function automatic logic is_nic(logic [28:0] a);
		return a[28:11] == 18'(29'h7FE0000 >> 11);
	endfunction
	int unsigned n_bursts = 0, n_writes = 0, errors = 0;
	always_ff @(posedge rclk) begin
		logic [63:0] v;
		v = xs_ddr();
		DDRAM_DOUT_READY <= 1'b0;
		DDRAM_BUSY <= (v[3:0] < 4);                    // 25 % waitrequest
		if (DDRAM_RD && !DDRAM_BUSY) begin
			if (rd_left != 0) begin $display("ERROR read while a burst is outstanding"); errors++; end
			if (DDRAM_ADDR[28:16] != 13'h0600 && !is_nic(DDRAM_ADDR)) begin $display("ERROR address %h", DDRAM_ADDR); errors++; end
			if (is_nic(DDRAM_ADDR) && DDRAM_BURSTCNT != 1) begin $display("ERROR nic burst %0d", DDRAM_BURSTCNT); errors++; end
			rd_left <= DDRAM_BURSTCNT; rd_ptr <= DDRAM_ADDR[15:0]; rd_nic <= is_nic(DDRAM_ADDR);
			rd_wait <= 3 + v[12:8];                      // 3 .. 34 clocks to the first beat
			n_bursts++;
		end else if (rd_left != 0) begin
			if (rd_wait != 0) rd_wait <= rd_wait - 1;
			else if (v[22:20] != 0) begin                // gaps between beats
				DDRAM_DOUT <= rd_nic ? nicm[rd_ptr[10:0]] : ddr[rd_ptr];
				DDRAM_DOUT_READY <= 1'b1;
				rd_ptr <= rd_ptr + 1'd1;
				rd_left <= rd_left - 1;
			end
		end
		if (DDRAM_WE && !DDRAM_BUSY) begin
			if (DDRAM_BURSTCNT != 1) begin $display("ERROR write burst %0d", DDRAM_BURSTCNT); errors++; end
			if (is_nic(DDRAM_ADDR)) nicm[DDRAM_ADDR[10:0]] <= merge(nicm[DDRAM_ADDR[10:0]], DDRAM_DIN, DDRAM_BE);
			else begin
				if (DDRAM_ADDR[28:16] != 13'h0600) begin $display("ERROR address %h", DDRAM_ADDR); errors++; end
				ddr[DDRAM_ADDR[15:0]] <= merge(ddr[DDRAM_ADDR[15:0]], DDRAM_DIN, DDRAM_BE);
			end
			n_writes++;
		end
	end

	// ---------------------------------------- the network card's DDR client
	// as x68030_nic drives it: a request held until nic_done is seen at a
	// sysclk edge, read data taken there, the request then down for two clocks
	// or more. Its own random numbers, so that the other traffic (and the hash)
	// is the same with and without it.
	int unsigned n_nrd = 0, n_nwr = 0, nic_t = 0, nic_tmax = 0;
`ifdef X68030_NIC
	logic sclk = 0;
	always @(posedge rclk) sclk <= ~sclk;
	logic [63:0] rs_nic = 64'h2545f4914f6cdd1d;
	logic [63:0] nic_ref [0:2047];
	int unsigned gap = 20;
	function automatic logic [63:0] xs_nic();
		rs_nic = rs_nic ^ (rs_nic << 13); rs_nic = rs_nic ^ (rs_nic >> 7); rs_nic = rs_nic ^ (rs_nic << 17);
		return rs_nic;
	endfunction
	initial for (int i = 0; i < 2048; i++) begin nicm[i] = 64'(i) * 64'h100000001b3; nic_ref[i] = 64'(i) * 64'h100000001b3; end
	always @(posedge sclk) if (rst_n) begin
		logic [63:0] v, w;
		v = xs_nic(); w = xs_nic();
		if (nic_rd || nic_we) begin
			nic_t <= nic_t + 1;
			if (nic_t > 40000) begin $display("ERROR nic timeout"); errors++; nic_t <= 0; end
			if (nic_done) begin
				if (nic_t > nic_tmax) nic_tmax = nic_t;
				if (nic_rd) begin
					n_nrd++;
					if (nic_dout !== nic_ref[nic_addr[10:0]]) begin
						$display("ERROR nic read %h: %h want %h", nic_addr, nic_dout, nic_ref[nic_addr[10:0]]); errors++;
					end
				end else begin
					n_nwr++; nic_ref[nic_addr[10:0]] = merge(nic_ref[nic_addr[10:0]], nic_din, nic_be);
				end
				nic_rd <= 0; nic_we <= 0; gap <= (v[3:0] == 0) ? 200 + v[15:8] : 1 + v[6:4];
			end
		end else if (nic_done && gap == 0) begin $display("ERROR nic_done stays up"); errors++; end
		else if (gap != 0) gap <= gap - 1;
		else begin
			nic_addr <= 29'h7FE0000 + {18'd0, v[30:20]}; nic_din <= w; nic_be <= v[19] ? 8'hff : v[18:11]; nic_t <= 0;
			if (v[10]) nic_rd <= 1; else nic_we <= 1;
		end
	end
`endif

	// -------------------------------------------------------------- checks
	logic [63:0] hash = 64'hcbf29ce484222325;
	task automatic mix(input logic [63:0] x);
		hash = (hash ^ x) * 64'h100000001b3;
	endtask

	task automatic clk(int n = 1);
		repeat (n) @(posedge rclk);
		#0.5;
	endtask

	task automatic cpu_op(input int kind);   // 0 read, 1 write, 2 read-modify-write
		// (Verilator: no initializers on locals of tasks that wait)
		logic [17:0] a;
		logic [15:0] w, m, want, oldw;
		logic [1:0]  be;
		logic [15:0] widx;
		int lane;
		int unsigned t;
		a = 18'(rnd(1 << 18)); w = 16'(rnd(65536)); m = 16'(rnd(65536));
		be = 2'(1 + rnd(3)); widx = a[17:2]; lane = int'(a[1:0]); t = 0;
		cpu_addr = a; cpu_wdat = w; cpu_rmwmask = m;
		if (kind == 0) cpu_rd = 1; else if (kind == 1) cpu_wr = be; else cpu_rmw = be;
		while (!cpu_ack) begin clk(); if (++t > 20000) begin $display("ERROR cpu timeout"); errors++; break; end end
		oldw = ref_m[widx][lane*16 +: 16];
		if (kind == 0) begin
			if (cpu_rdat !== oldw) begin
				$display("ERROR cpu read %h: %h, want %h", a, cpu_rdat, oldw); errors++;
			end
			mix({46'd0, a} ^ {48'd0, cpu_rdat} << 20);
		end else begin
			want = (kind == 1) ? w : ((oldw & ~m) | (w & m));
			ref_m[widx] = merge(ref_m[widx], {4{want}}, 8'({be[1], be[0]}) << (lane*2));
		end
		cpu_rd = 0; cpu_wr = 0; cpu_rmw = 0;
		clk(2 + rnd(3));                                 // the 40 MHz side has it down for a clock of its own or more
	endtask

	task automatic copy_op();
		logic [10:0] s, d;
		logic [3:0]  p;
		logic [63:0] buf_m [0:31];
		logic [7:0]  be;
		logic        a0;
		int unsigned t;
		s = 11'(rnd(2048)); d = 11'(rnd(2048)); p = 4'(rnd(16));
		be = {{2{p[3]}}, {2{p[2]}}, {2{p[1]}}, {2{p[0]}}}; a0 = cpy_ack; t = 0;
		if (rnd(4) == 0) d = s;                          // in place
		cpy_src = {6'd0, s}; cpy_dst = {6'd0, d}; cpy_plane = p; cpy_req = 1;
		while (cpy_ack == a0) begin clk(); if (++t > 50000) begin $display("ERROR copy timeout"); errors++; break; end end
		for (int i = 0; i < 32; i++) buf_m[i] = ref_m[{s, 5'(i)}];
		for (int i = 0; i < 32; i++) ref_m[{d, 5'(i)}] = merge(ref_m[{d, 5'(i)}], buf_m[i], be);
		cpy_req = 0;
		clk(2 + rnd(3));
	endtask

	// hold t0 and/or t1 on a line, wait for the fill, then read all 64 words
	// through the video clock port and compare
	int unsigned n_lines = 0, n_words = 0;
	task automatic video_op();
		int sel;                                 // 0: t0, 1: t1, 2: both, same line
		logic [9:0] l0, l1;
		int unsigned t;
		sel = rnd(3); l0 = 10'(rnd(1024)); l1 = 10'(rnd(1024)); t = 0;
		if (sel == 2) l1 = l0;
		if (sel != 1) begin t0_addr = {6'd0, l0, 6'd0}; t0_rd = 1; end
		if (sel != 0) begin t1_addr = {6'd0, l1, 6'd0}; t1_rd = 1; end
		while (!(((sel == 1) || (dut.t0_valid && dut.t0_tag == {6'd0, l0})) &&
		         ((sel == 0) || (dut.t1_valid && dut.t1_tag == {6'd0, l1})))) begin
			clk(); if (++t > 50000) begin $display("ERROR fill timeout"); errors++; break; end
		end
		for (int i = 0; i < 64; i++) begin
			@(negedge vclk);
			t0_addr[5:0] = 6'(i); t1_addr[5:0] = 6'(i);
			@(posedge vclk); #0.5;
			if (sel != 1) begin
				if ({t0_rdat3, t0_rdat2, t0_rdat1, t0_rdat0} !== ref_m[{l0, 6'(i)}]) begin
					$display("ERROR t0 line %h word %0d: %h want %h", l0, i,
					         {t0_rdat3, t0_rdat2, t0_rdat1, t0_rdat0}, ref_m[{l0, 6'(i)}]); errors++;
				end
				mix({t0_rdat3, t0_rdat2, t0_rdat1, t0_rdat0}); n_words++;
			end
			if (sel != 0) begin
				if ({t1_rdat3, t1_rdat2, t1_rdat1, t1_rdat0} !== ref_m[{l1, 6'(i)}]) begin
					$display("ERROR t1 line %h word %0d: %h want %h", l1, i,
					         {t1_rdat3, t1_rdat2, t1_rdat1, t1_rdat0}, ref_m[{l1, 6'(i)}]); errors++;
				end
				mix({t1_rdat3, t1_rdat2, t1_rdat1, t1_rdat0}); n_words++;
			end
		end
		n_lines++;
		// leave the line requested for a while (CPU writes and copies then hit
		// a held line), or drop it
		if (rnd(2) == 0) begin t0_rd = 0; t1_rd = 0; end
		@(posedge rclk); #0.5;
	endtask

	int unsigned ops;
	initial begin
		int seed;
		int unsigned n_ops [5];
		if (!$value$plusargs("seed=%d", seed)) seed = 1;
		if (!$value$plusargs("ops=%d", ops)) ops = 20000;
		rs_tb  = 64'h9e3779b97f4a7c15 ^ 64'(seed);
		rs_ddr = 64'hd1b54a32d192ed03 ^ (64'(seed) << 32);
		for (int i = 0; i < 65536; i++) begin
			logic [63:0] v;
			v = xs_tb();
			ddr[i] = v; ref_m[i] = v;
		end
		for (int i = 0; i < 5; i++) n_ops[i] = 0;
		clk(5); rst_n = 1;
		for (int unsigned k = 0; k < ops; k++) begin
			int r, kind;
			r = rnd(16);
			kind = (r < 4) ? 0 : (r < 7) ? 1 : (r < 9) ? 2 : (r < 11) ? 3 : 4;
			n_ops[kind]++;
			case (kind)
				0, 1, 2: cpu_op(kind);
				3: copy_op();
				default: video_op();
			endcase
			if (errors > 20) break;
		end
		// the DDR model must end up holding the reference
		clk(50);
		for (int i = 0; i < 65536; i++) if (ddr[i] !== ref_m[i]) begin
			if (errors < 30) $display("ERROR memory word %h: %h want %h", i, ddr[i], ref_m[i]);
			errors++;
		end
`ifdef X68030_NIC
		if (n_nrd < 1000 || n_nwr < 1000) begin $display("ERROR nic: %0d reads, %0d writes", n_nrd, n_nwr); errors++; end
		for (int i = 0; i < 2048; i++) if (!(nic_we && nic_addr[10:0] == 11'(i)) && nicm[i] !== nic_ref[i]) begin
			$display("ERROR nic word %h: %h want %h", i, nicm[i], nic_ref[i]); errors++;
		end
		$display("NIC reads=%0d writes=%0d longest wait=%0d sysclk", n_nrd, n_nwr, nic_tmax);
`endif
		$display("DONE DOUT_REG=%0d ops=%0d reads=%0d writes=%0d rmw=%0d copies=%0d lines=%0d words=%0d bursts=%0d ddr_writes=%0d hash=%h time=%0t errors=%0d",
		         DOUT_REG, ops, n_ops[0], n_ops[1], n_ops[2], n_ops[3], n_lines, n_words, n_bursts, n_writes, hash, $time, errors);
		$finish;
	end
endmodule
