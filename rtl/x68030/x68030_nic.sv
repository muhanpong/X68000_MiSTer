// SPDX-License-Identifier: GPL-3.0-or-later
// The Nereid's Ethernet controller for the X68030MMU build: MiSTer NetBridge's
// NE2000 (rtl/netbridge) at $ECE300-$ECE33F.
//
// As NetBSD's ne at intio (sys/arch/x68k/dev/if_ne_intio.c) uses it: register n
// is the byte at $ECE300 + 2n (D15-D8); the data port ($ECE320) takes words,
// D15-D8 first on the wire. The NE2000's bus is a byte wide, so a word at the
// data port is two accesses, 10h then 11h; elsewhere the low byte is not used
// and reads as FF.
//
// The NE2000 runs on sysclk. Its DDR requests go to tvram_ddr (80 MHz, same
// PLL) as a client of the text VRAM's DDR port: m_rd or m_we stays up with its
// address and data until m_done, which stays up until the request is gone.
module x68030_nic #(
	// locally administered; bytes 1-2 as NetBridge's own cores have them
	parameter [47:0] MAC = 48'h02_4E_45_58_33_01
) (
	input  wire        clk,
	input  wire        ce,        // sys_ce
	input  wire        rstn,
	input  wire        enable,

	input  wire        cs,        // $ECE300-$ECE33F
	input  wire  [5:1] addr,
	input  wire        rd,        // b_rd, b_wr: levels for the bus cycle
	input  wire  [1:0] wr,
	input  wire        uds,
	input  wire        lds,
	input  wire [15:0] wdat,
	output reg  [15:0] rdat = 16'hffff,
	output wire        doe,
	output wire        iowait,
	output wire        irq,

	output wire [28:0] m_addr,
	output wire        m_rd,
	output wire        m_we,
	output wire [63:0] m_din,
	output wire  [7:0] m_be,
	input  wire [63:0] m_dout,
	input  wire        m_done
);

wire req  = cs && enable && (rd || |wr);
wire data = addr[5:4] == 2'b10;                  // 10h-17h: the data port

// one bus cycle: ST_E the high byte, ST_O the data port's low byte, ST_D done
localparam [2:0] ST_I = 3'd0, ST_E = 3'd1, ST_EQ = 3'd2, ST_O = 3'd3, ST_OQ = 3'd4, ST_D = 3'd5;
reg  [2:0] st = ST_I;
wire       io_e = st == ST_E && uds;
wire       io_o = st == ST_O && lds && data;
wire [7:0] q;

always @(posedge clk) begin
	if (!rstn || !req) st <= ST_I;
	else case (st)
		ST_I:  if (ce) st <= ST_E;
		ST_E:  begin rdat <= 16'hffff; st <= ST_EQ; end
		ST_EQ: begin if (uds) rdat[15:8] <= q; st <= ST_O; end
		ST_O:  st <= ST_OQ;
		ST_OQ: begin if (lds && data) rdat[7:0] <= q; st <= ST_D; end
		default: ;
	endcase
end

assign iowait = req && st != ST_D;
assign doe    = cs && enable && rd;

// DDR: the request is accepted, and read data given, when tvram_ddr is done.
// m_done comes from an 80 MHz register, up to 25 ns late on the way: one
// register takes it first, or the request could end and rdy not come. It
// counts only while there is a request, so the last one's is not taken again.
reg  rdy = 1'b0, done_q = 1'b0;
wire done_a = m_done && (m_rd || m_we);
wire done   = done_q && done_a;
always @(posedge clk) begin
	done_q <= done_a;
	rdy    <= m_rd && done;
end

netbridge_ne2000 #(.MAC(MAC)) nic (
	.clk(clk), .reset(!rstn), .enable(enable),
	.io_address(data ? {4'b1000, io_o} : addr), .io_read(rd && (io_e || io_o)), .io_write(|wr && (io_e || io_o)),
	.io_cs(1'b1), .io_writedata(io_o ? wdat[7:0] : wdat[15:8]), .io_readdata(q), .irq(irq),
	.ddr_addr(m_addr), .ddr_rd(m_rd), .ddr_we(m_we), .ddr_din(m_din), .ddr_be(m_be),
	.ddr_busy(!done), .ddr_dout(m_dout), .ddr_dout_ready(rdy)
);

endmodule
