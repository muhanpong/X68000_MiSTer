module tvram_ddr #(
	// 1: DDRAM_DOUT and DDRAM_DOUT_READY pass through registers before use
	// (all the builds now): a falling-edge one, then a rising-edge one. The HPS read
	// data then reaches the MLAB write ports from a fabric register, not
	// straight from the f2sdram port, whose hold margin into the MLABs is a
	// few ps. Everything that depends on read data sees it one clock later.
	parameter DOUT_REG = 0
) (
	input  logic        rclk,
	input  logic        vclk,
	input  logic        ram_ce,
	input  logic        rst_n,

	input  logic [17:0] cpu_addr,
	input  logic [15:0] cpu_wdat,
	input  logic        cpu_rd,
	input  logic [1:0]  cpu_wr,
	input  logic [1:0]  cpu_rmw,
	input  logic [15:0] cpu_rmwmask,
	output logic [15:0] cpu_rdat,
	output logic        cpu_ack,

	input  logic [16:0] cpy_src,
	input  logic [16:0] cpy_dst,
	input  logic [3:0]  cpy_plane,
	input  logic        cpy_req,
	output logic        cpy_ack,

	input  logic [21:0] t0_addr,
	input  logic        t0_rd,
	output logic [15:0] t0_rdat0,
	output logic [15:0] t0_rdat1,
	output logic [15:0] t0_rdat2,
	output logic [15:0] t0_rdat3,
	input  logic [21:0] t1_addr,
	input  logic        t1_rd,
	output logic [15:0] t1_rdat0,
	output logic [15:0] t1_rdat1,
	output logic [15:0] t1_rdat2,
	output logic [15:0] t1_rdat3,

	// another client of the DDR port, served when the video, the copies and
	// the CPU want nothing (X68030_NIC: x68030_nic; without it, not there):
	// single words, nic_rd or nic_we held until nic_done, which stays up
	// until both are down. From sysclk, whose edges are rclk edges.
	input  logic [28:0] nic_addr,
	input  logic        nic_rd,
	input  logic        nic_we,
	input  logic [63:0] nic_din,
	input  logic [7:0]  nic_be,
	output logic [63:0] nic_dout,
	output logic        nic_done,

	// one more, the same way, before that one (X68030_XMEM: x68030_xmem):
	// a read is two words from an even address
	input  logic [28:0] xm_addr,
	input  logic        xm_rd,
	input  logic        xm_we,
	input  logic [63:0] xm_din,
	input  logic [7:0]  xm_be,
	output logic [127:0] xm_dout,
	output logic        xm_done,

	output logic        DDRAM_CLK,
	output logic [7:0]  DDRAM_BURSTCNT,
	output logic [28:0] DDRAM_ADDR,
	output logic [63:0] DDRAM_DIN,
	output logic [7:0]  DDRAM_BE,
	output logic        DDRAM_RD,
	output logic        DDRAM_WE,
	input  logic [63:0] DDRAM_DOUT,
	input  logic        DDRAM_DOUT_READY,
	input  logic        DDRAM_BUSY
);

	localparam logic [28:0] DDR_BASE = 29'h06000000;

`ifdef X68030_XMEM
	typedef enum logic [4:0] {
`else
	typedef enum logic [3:0] {
`endif
		S_RESET,
		S_IDLE,
		S_VID_CMD,
		S_VID_DATA,
		S_CPU_RD_CMD,
		S_CPU_RD_DATA,
		S_CPU_WR_CMD,
		S_CPU_RMW_RD_CMD,
		S_CPU_RMW_RD_DATA,
		S_CPU_RMW_WR_CMD,
		S_CPY_RD_CMD,
		S_CPY_RD_DATA,
		S_CPY_WR_CMD
`ifdef X68030_NIC
		, S_NIC_RD_CMD,
		S_NIC_RD_DATA,
		S_NIC_WR_CMD
`endif
`ifdef X68030_XMEM
		, S_XM_RD_CMD,
		S_XM_RD_DATA,
		S_XM_WR_CMD
`endif
	} state_t;

	state_t state = S_RESET;

	logic rst_s0 = 1'b0;
	logic rst_s  = 1'b0;
	logic [7:0] reset_drain = 8'd0;

	logic [15:0] t0_tag = 16'hffff;
	logic [15:0] t1_tag = 16'hffff;
	logic        t0_valid = 1'b0;
	logic        t1_valid = 1'b0;
	logic        fill_t0 = 1'b0;
	logic        fill_t1 = 1'b0;
	logic [5:0]  fill_count = 6'd0;


	// DOUT_REG: the HPS port's read data and valid flag are taken on the falling
	// edge, then on the rising edge, one rclk later as with a single register.
	// The falling-edge capture leaves the HPS-to-fabric hold check half a clock
	// of margin, where a rising-edge capture had picoseconds on some placements.
	logic [63:0] dout_n = 64'd0;
	logic        dout_ready_n = 1'b0;
	logic [63:0] dout_q = 64'd0;
	logic        dout_ready_q = 1'b0;
	always_ff @(negedge rclk) begin
		dout_n       <= DDRAM_DOUT;
		dout_ready_n <= DDRAM_DOUT_READY;
	end
	always_ff @(posedge rclk) begin
		dout_q       <= dout_n;
		dout_ready_q <= dout_ready_n;
	end
	wire [63:0] dout       = DOUT_REG ? dout_q       : DDRAM_DOUT;
	wire        dout_ready = DOUT_REG ? dout_ready_q : DDRAM_DOUT_READY;

	wire fill_we0 = (state == S_VID_DATA) && dout_ready && fill_t0 && ram_ce;
	wire fill_we1 = (state == S_VID_DATA) && dout_ready && fill_t1 && ram_ce;

	CACHEMEMWN #(.awidth(6), .ramtype("MLAB")) T00Rcache (
		.data(dout[15:0]),  .rdaddress(t0_addr[5:0]), .rdclock(vclk),
		.wraddress(fill_count), .wrclock(rclk), .wren(fill_we0), .q(t0_rdat0));
	CACHEMEMWN #(.awidth(6), .ramtype("MLAB")) T01Rcache (
		.data(dout[31:16]), .rdaddress(t0_addr[5:0]), .rdclock(vclk),
		.wraddress(fill_count), .wrclock(rclk), .wren(fill_we0), .q(t0_rdat1));
	CACHEMEMWN #(.awidth(6), .ramtype("MLAB")) T02Rcache (
		.data(dout[47:32]), .rdaddress(t0_addr[5:0]), .rdclock(vclk),
		.wraddress(fill_count), .wrclock(rclk), .wren(fill_we0), .q(t0_rdat2));
	CACHEMEMWN #(.awidth(6), .ramtype("MLAB")) T03Rcache (
		.data(dout[63:48]), .rdaddress(t0_addr[5:0]), .rdclock(vclk),
		.wraddress(fill_count), .wrclock(rclk), .wren(fill_we0), .q(t0_rdat3));

	CACHEMEMWN #(.awidth(6), .ramtype("MLAB")) T10Rcache (
		.data(dout[15:0]),  .rdaddress(t1_addr[5:0]), .rdclock(vclk),
		.wraddress(fill_count), .wrclock(rclk), .wren(fill_we1), .q(t1_rdat0));
	CACHEMEMWN #(.awidth(6), .ramtype("MLAB")) T11Rcache (
		.data(dout[31:16]), .rdaddress(t1_addr[5:0]), .rdclock(vclk),
		.wraddress(fill_count), .wrclock(rclk), .wren(fill_we1), .q(t1_rdat1));
	CACHEMEMWN #(.awidth(6), .ramtype("MLAB")) T12Rcache (
		.data(dout[47:32]), .rdaddress(t1_addr[5:0]), .rdclock(vclk),
		.wraddress(fill_count), .wrclock(rclk), .wren(fill_we1), .q(t1_rdat2));
	CACHEMEMWN #(.awidth(6), .ramtype("MLAB")) T13Rcache (
		.data(dout[63:48]), .rdaddress(t1_addr[5:0]), .rdclock(vclk),
		.wraddress(fill_count), .wrclock(rclk), .wren(fill_we1), .q(t1_rdat3));

	logic        cpu_done = 1'b0;
	logic [1:0]  cpu_lane = 2'd0;
	logic [15:0] cpu_wdat_l = 16'd0;
	logic [15:0] cpu_mask_l = 16'd0;
	logic [1:0]  cpu_be_l = 2'd0;
	logic [15:0] rmw_result = 16'd0;

	wire cpu_req = cpu_rd || (|cpu_wr) || (|cpu_rmw);
	assign cpu_ack = cpu_done && cpu_req;

	function automatic logic [15:0] select_word(
		input logic [63:0] qword,
		input logic [1:0] lane
	);
		case (lane)
			2'd0: select_word = qword[15:0];
			2'd1: select_word = qword[31:16];
			2'd2: select_word = qword[47:32];
			default: select_word = qword[63:48];
		endcase
	endfunction

	function automatic logic [7:0] lane_be(
		input logic [1:0] lane,
		input logic [1:0] be
	);
		case (lane)
			2'd0: lane_be = {6'd0, be[1], be[0]};
			2'd1: lane_be = {4'd0, be[1], be[0], 2'd0};
			2'd2: lane_be = {2'd0, be[1], be[0], 4'd0};
			default: lane_be = {be[1], be[0], 6'd0};
		endcase
	endfunction

	logic cpy_seen = 1'b0;
	logic cpy_pending = 1'b0;
	logic [10:0] cpy_src_l = 11'd0;
	logic [10:0] cpy_dst_l = 11'd0;
	logic [3:0]  cpy_plane_l = 4'd0;
	logic [5:0]  cpy_count = 6'd0;

	(* ramstyle = "MLAB, no_rw_check" *) logic [63:0] cpy_buffer [0:31];

	function automatic logic [7:0] plane_be(input logic [3:0] plane);
		plane_be = {{2{plane[3]}}, {2{plane[2]}},
		            {2{plane[1]}}, {2{plane[0]}}};
	endfunction

	// What the other side of this port wants comes from logic that has up to
	// two rclk to settle (X68000.sdc: the 40 MHz side's signals, and the video's
	// with the mode registers in them). The state machine looks at every rclk
	// and is one-hot: if some of its bits saw a request and others not yet, no
	// state would be left and the port, the text screen with it, would stop for
	// good. So it sees them through registers:
	// * the video's request when it was the same at two edges;
	// * the others' strobes once registered: when the state machine acts on one,
	//   the address and data given with it (or before) have had their two rclk;
	//   and not twice for one strobe: _low says that it was down in between.
	logic [16:0] t0_first = 17'd0, t0_good = 17'd0;
	logic [16:0] t1_first = 17'd0, t1_good = 17'd0;
	logic        c_rd = 1'b0, c_low = 1'b1;
	logic [1:0]  c_wr = 2'd0, c_rmw = 2'd0;
	logic        c_cpy = 1'b0;
	wire         c_req = c_rd || (|c_wr) || (|c_rmw);
	wire         c_go  = c_low && !cpu_done;
`ifdef X68030_NIC
	logic        n_rd = 1'b0, n_we = 1'b0, n_low = 1'b1;
`endif
`ifdef X68030_XMEM
	logic        m_rd = 1'b0, m_we = 1'b0, m_low = 1'b1;
`endif
	always_ff @(posedge rclk) begin
		t0_first <= {t0_rd, t0_addr[21:6]};
		t1_first <= {t1_rd, t1_addr[21:6]};
		if (t0_first == {t0_rd, t0_addr[21:6]}) t0_good <= t0_first;
		if (t1_first == {t1_rd, t1_addr[21:6]}) t1_good <= t1_first;
		c_rd  <= cpu_rd;
		c_wr  <= cpu_wr;
		c_rmw <= cpu_rmw;
		c_cpy <= cpy_req;
		if (!c_req) c_low <= 1'b1;
		else if (state == S_IDLE && next_cpu) c_low <= 1'b0;
`ifdef X68030_NIC
		n_rd <= nic_rd;
		n_we <= nic_we;
		if (!n_rd && !n_we) n_low <= 1'b1;
		else if (state == S_IDLE && next_nic) n_low <= 1'b0;
`endif
`ifdef X68030_XMEM
		m_rd <= xm_rd;
		m_we <= xm_we;
		if (!m_rd && !m_we) m_low <= 1'b1;
		else if (state == S_IDLE && next_xm) m_low <= 1'b0;
`endif
	end

	wire t0_miss = t0_good[16] && (!t0_valid || t0_tag != t0_good[15:0]);
	wire t1_miss = t1_good[16] && (!t1_valid || t1_tag != t1_good[15:0]);
	// what S_IDLE takes, in this order
	wire next_vid = t0_miss || t1_miss || cpy_pending;
	wire next_cpu = !next_vid && c_go && c_req;
`ifdef X68030_XMEM
	wire next_xm  = !next_vid && !next_cpu && m_low && !xm_done && (m_rd || m_we);
`else
	wire next_xm  = 1'b0;
`endif
`ifdef X68030_NIC
	wire next_nic = !next_vid && !next_cpu && !next_xm && n_low && !nic_done && (n_rd || n_we);
`endif

	assign DDRAM_CLK = rclk;
`ifndef X68030_NIC
	assign nic_dout = 64'd0;
	assign nic_done = 1'b0;
`endif
`ifdef X68030_XMEM
	logic xm_second = 1'b0;
`else
	assign xm_dout = 128'd0;
	assign xm_done = 1'b0;
`endif

	always_ff @(posedge rclk) begin
		rst_s0 <= rst_n;
		rst_s  <= rst_s0;

		if (!rst_s) begin
			state          <= S_RESET;
			reset_drain    <= 8'd0;
			DDRAM_BURSTCNT <= 8'd1;
			DDRAM_ADDR     <= DDR_BASE;
			DDRAM_DIN      <= 64'd0;
			DDRAM_BE       <= 8'd0;
			DDRAM_RD       <= 1'b0;
			DDRAM_WE       <= 1'b0;
			t0_valid       <= 1'b0;
			t1_valid       <= 1'b0;
			cpu_done       <= 1'b0;
			cpy_seen       <= 1'b0;
			cpy_pending    <= 1'b0;
			cpy_ack        <= 1'b0;
`ifdef X68030_NIC
			nic_done       <= 1'b0;
`endif
`ifdef X68030_XMEM
			xm_done        <= 1'b0;
`endif
		end else begin
`ifdef X68030_XMEM
			if (!xm_rd && !xm_we) xm_done <= 1'b0;
`endif
`ifdef X68030_NIC
			if (!nic_rd && !nic_we) nic_done <= 1'b0;
`endif
			if (!c_cpy)
				cpy_seen <= 1'b0;
			else if (!cpy_seen) begin
				cpy_seen    <= 1'b1;
				cpy_pending <= 1'b1;
				cpy_src_l   <= cpy_src[10:0];
				cpy_dst_l   <= cpy_dst[10:0];
				cpy_plane_l <= cpy_plane;
			end

			if (!cpu_req)
				cpu_done <= 1'b0;

			case (state)
			S_RESET: begin
				DDRAM_RD <= 1'b0;
				DDRAM_WE <= 1'b0;
				if (!DDRAM_BUSY) begin
					reset_drain <= reset_drain + 1'd1;
					if (reset_drain == 8'hff)
						state <= S_IDLE;
				end
			end

			S_IDLE: begin
				DDRAM_RD <= 1'b0;
				DDRAM_WE <= 1'b0;

				if (t0_miss) begin
					t0_tag         <= t0_good[15:0];
					t0_valid       <= 1'b0;
					fill_t0        <= 1'b1;
					fill_t1        <= t1_miss && (t1_good[15:0] == t0_good[15:0]);
					if (t1_miss && (t1_good[15:0] == t0_good[15:0])) begin
						t1_tag   <= t0_good[15:0];
						t1_valid <= 1'b0;
					end
					fill_count      <= 6'd0;
					DDRAM_ADDR      <= DDR_BASE | {13'd0, t0_good[9:0], 6'd0};
					DDRAM_BURSTCNT  <= 8'd64;
					DDRAM_BE        <= 8'hff;
					DDRAM_RD        <= 1'b1;
					state            <= S_VID_CMD;
				end else if (t1_miss) begin
					t1_tag         <= t1_good[15:0];
					t1_valid       <= 1'b0;
					fill_t0        <= 1'b0;
					fill_t1        <= 1'b1;
					fill_count     <= 6'd0;
					DDRAM_ADDR     <= DDR_BASE | {13'd0, t1_good[9:0], 6'd0};
					DDRAM_BURSTCNT <= 8'd64;
					DDRAM_BE       <= 8'hff;
					DDRAM_RD       <= 1'b1;
					state           <= S_VID_CMD;
				end else if (cpy_pending) begin
					cpy_pending    <= 1'b0;
					cpy_count      <= 6'd0;
					DDRAM_ADDR     <= DDR_BASE | {13'd0, cpy_src_l, 5'd0};
					DDRAM_BURSTCNT <= 8'd32;
					DDRAM_BE       <= 8'hff;
					DDRAM_RD       <= 1'b1;
					state           <= S_CPY_RD_CMD;
					if (t0_valid && t0_tag[9:0] == cpy_dst_l[10:1]) t0_valid <= 1'b0;
					if (t1_valid && t1_tag[9:0] == cpy_dst_l[10:1]) t1_valid <= 1'b0;
				end else if (c_go && (|c_rmw)) begin
					cpu_lane       <= cpu_addr[1:0];
					cpu_wdat_l     <= cpu_wdat;
					cpu_mask_l     <= cpu_rmwmask;
					cpu_be_l       <= cpu_rmw;
					DDRAM_ADDR     <= DDR_BASE | {13'd0, cpu_addr[17:2]};
					DDRAM_BURSTCNT <= 8'd1;
					DDRAM_BE       <= 8'hff;
					DDRAM_RD       <= 1'b1;
					state           <= S_CPU_RMW_RD_CMD;
				end else if (c_go && c_rd) begin
					cpu_lane       <= cpu_addr[1:0];
					DDRAM_ADDR     <= DDR_BASE | {13'd0, cpu_addr[17:2]};
					DDRAM_BURSTCNT <= 8'd1;
					DDRAM_BE       <= 8'hff;
					DDRAM_RD       <= 1'b1;
					state           <= S_CPU_RD_CMD;
				end else if (c_go && (|c_wr)) begin
					cpu_lane       <= cpu_addr[1:0];
					cpu_wdat_l     <= cpu_wdat;
					cpu_be_l       <= cpu_wr;
					DDRAM_ADDR     <= DDR_BASE | {13'd0, cpu_addr[17:2]};
					DDRAM_BURSTCNT <= 8'd1;
					state           <= S_CPU_WR_CMD;
					if (t0_valid && t0_tag[9:0] == cpu_addr[17:8]) t0_valid <= 1'b0;
					if (t1_valid && t1_tag[9:0] == cpu_addr[17:8]) t1_valid <= 1'b0;
				end
`ifdef X68030_XMEM
				else if (next_xm) begin
					DDRAM_ADDR     <= xm_addr;
					DDRAM_BURSTCNT <= m_rd ? 8'd2 : 8'd1;
					DDRAM_DIN      <= xm_din;
					DDRAM_BE       <= m_rd ? 8'hff : xm_be;
					DDRAM_RD       <= m_rd;
					DDRAM_WE       <= !m_rd;
					xm_second      <= 1'b0;
					state           <= m_rd ? S_XM_RD_CMD : S_XM_WR_CMD;
				end
`endif
`ifdef X68030_NIC
				else if (next_nic) begin
					DDRAM_ADDR     <= nic_addr;
					DDRAM_BURSTCNT <= 8'd1;
					DDRAM_DIN      <= nic_din;
					DDRAM_BE       <= n_rd ? 8'hff : nic_be;
					DDRAM_RD       <= n_rd;
					DDRAM_WE       <= !n_rd;
					state           <= n_rd ? S_NIC_RD_CMD : S_NIC_WR_CMD;
				end
`endif
			end

`ifdef X68030_XMEM
			S_XM_RD_CMD: begin
				if (!DDRAM_BUSY) begin
					DDRAM_RD <= 1'b0;
					state    <= S_XM_RD_DATA;
				end
			end

			S_XM_RD_DATA: begin
				if (dout_ready) begin
					xm_dout   <= {dout, xm_dout[127:64]};
					xm_second <= 1'b1;
					if (xm_second) begin
						xm_done <= 1'b1;
						state   <= S_IDLE;
					end
				end
			end

			S_XM_WR_CMD: begin
				if (!DDRAM_BUSY) begin
					DDRAM_WE <= 1'b0;
					xm_done  <= 1'b1;
					state    <= S_IDLE;
				end
			end
`endif

`ifdef X68030_NIC
			S_NIC_RD_CMD: begin
				if (!DDRAM_BUSY) begin
					DDRAM_RD <= 1'b0;
					state    <= S_NIC_RD_DATA;
				end
			end

			S_NIC_RD_DATA: begin
				if (dout_ready) begin
					nic_dout <= dout;
					nic_done <= 1'b1;
					state    <= S_IDLE;
				end
			end

			S_NIC_WR_CMD: begin
				if (!DDRAM_BUSY) begin
					DDRAM_WE <= 1'b0;
					nic_done <= 1'b1;
					state    <= S_IDLE;
				end
			end
`endif

			S_VID_CMD: begin
				if (!DDRAM_BUSY) begin
					DDRAM_RD <= 1'b0;
					state    <= S_VID_DATA;
				end
			end

			S_VID_DATA: begin
				if (dout_ready) begin
					fill_count <= fill_count + 1'd1;
					if (fill_count == 6'd63) begin
						if (fill_t0) t0_valid <= 1'b1;
						if (fill_t1) t1_valid <= 1'b1;
						state <= S_IDLE;
					end
				end
			end

			S_CPU_RD_CMD: begin
				if (!DDRAM_BUSY) begin
					DDRAM_RD <= 1'b0;
					state    <= S_CPU_RD_DATA;
				end
			end

			S_CPU_RD_DATA: begin
				if (dout_ready) begin
					cpu_rdat <= select_word(dout, cpu_lane);
					cpu_done <= 1'b1;
					state    <= S_IDLE;
				end
			end

			S_CPU_WR_CMD: begin
				if (!DDRAM_WE) begin
					DDRAM_DIN <= {4{cpu_wdat_l}};
					DDRAM_BE  <= lane_be(cpu_lane, cpu_be_l);
					DDRAM_WE  <= 1'b1;
				end else if (!DDRAM_BUSY) begin
					DDRAM_WE <= 1'b0;
					cpu_done <= 1'b1;
					state    <= S_IDLE;
				end
			end

			S_CPU_RMW_RD_CMD: begin
				if (!DDRAM_BUSY) begin
					DDRAM_RD <= 1'b0;
					state    <= S_CPU_RMW_RD_DATA;
				end
			end

			S_CPU_RMW_RD_DATA: begin
				if (dout_ready) begin
					rmw_result <= (select_word(dout, cpu_lane) & ~cpu_mask_l) |
					              (cpu_wdat_l & cpu_mask_l);
					state <= S_CPU_RMW_WR_CMD;
				end
			end

			S_CPU_RMW_WR_CMD: begin
				if (!DDRAM_WE) begin
					DDRAM_BURSTCNT <= 8'd1;
					DDRAM_DIN      <= {4{rmw_result}};
					DDRAM_BE       <= lane_be(cpu_lane, cpu_be_l);
					DDRAM_WE       <= 1'b1;
				end else if (!DDRAM_BUSY) begin
					DDRAM_WE <= 1'b0;
					cpu_done <= 1'b1;
					state    <= S_IDLE;
					if (t0_valid && t0_tag[9:0] == cpu_addr[17:8]) t0_valid <= 1'b0;
					if (t1_valid && t1_tag[9:0] == cpu_addr[17:8]) t1_valid <= 1'b0;
				end
			end

			S_CPY_RD_CMD: begin
				if (!DDRAM_BUSY) begin
					DDRAM_RD <= 1'b0;
					state    <= S_CPY_RD_DATA;
				end
			end

			S_CPY_RD_DATA: begin
				if (dout_ready) begin
					cpy_buffer[cpy_count[4:0]] <= dout;
					cpy_count <= cpy_count + 1'd1;
					if (cpy_count == 6'd31) begin
						cpy_count <= 6'd0;
						state <= S_CPY_WR_CMD;
					end
				end
			end

			S_CPY_WR_CMD: begin
				if (!DDRAM_WE) begin
					DDRAM_ADDR     <= DDR_BASE | {13'd0, cpy_dst_l, 5'd0} |
					                  {24'd0, cpy_count[4:0]};
					DDRAM_BURSTCNT <= 8'd1;
					DDRAM_DIN      <= cpy_buffer[cpy_count[4:0]];
					DDRAM_BE       <= plane_be(cpy_plane_l);
					DDRAM_WE       <= 1'b1;
				end else if (!DDRAM_BUSY) begin
					DDRAM_WE <= 1'b0;
					if (cpy_count == 6'd31) begin
						cpy_ack <= ~cpy_ack;
						state   <= S_IDLE;
					end else begin
						cpy_count <= cpy_count + 1'd1;
					end
				end
			end

			default: state <= S_RESET;
			endcase
		end
	end

endmodule
