//--------------------------------------------------------------------------//
// x68030_xmem: memory above the X68000's 16 MB, for the X68030MMU build.   //
//                                                                          //
// $01000000-$07FFFFFF (112 MB), where the TS-6BE16 has its 16 MB and       //
// NetBSD/x68k looks for more in steps of 4 MB (EXTENDED_MEMORY). It is in  //
// the DE10-Nano's DDR3 at the same address plus $30000000; the first 16 MB //
// of that hold the text VRAM (tvram_ddr), whose DDR port this shares.      //
//                                                                          //
// The requests are x68030_l2's: whole lines to read, single longwords to   //
// write, one at a time, with address and data held until the answer. The   //
// DMAC has 24 address bits and cannot reach this memory, so nothing else   //
// writes it.                                                               //
//--------------------------------------------------------------------------//

module x68030_xmem
(
	input             clk,
	input             reset_n,

	input             req,
	input             rw,
	input             burst,
	input      [26:0] addr,
	input       [3:0] be,
	input      [31:0] wdata,
	input             ce,          // the requester's clock enable
	output            ready,
	output reg        valid,
	output reg        last,
	output reg  [1:0] word,
	output reg [31:0] rdata,

	// tvram_ddr's client port: held until x_done, which stays up until both
	// are down; a read is two 64-bit words from an even address
	output reg        x_rd,
	output reg        x_we,
	output     [28:0] x_addr,
	output     [63:0] x_din,
	output      [7:0] x_be,
	input     [127:0] x_dout,
	input             x_done
);

localparam S_IDLE = 2'd0, S_DDR = 2'd1, S_BEAT = 2'd2, S_END = 2'd3;
reg [1:0] st = S_IDLE;
reg [1:0] n;

// x_done comes from an 80 MHz register, up to 25 ns late on the way and from the
// middle of a clk too: one register takes it, and the state machines here and
// in x68030_l2 see only that, or some of their bits would see it and others not
reg done_q = 1'b0;
always @(posedge clk) done_q <= x_done;

assign ready  = (st == S_IDLE) & ~done_q;
assign x_addr = {5'b00110, addr[26:4], addr[3] & ~rw};
assign x_din  = {2{wdata}};
assign x_be   = addr[2] ? {be, 4'd0} : {4'd0, be};

// the longword asked for, then its neighbour, then the other two
wire [1:0] w = addr[3:2] ^ n;

always @(posedge clk) begin
	if (~reset_n) begin
		st <= S_IDLE; x_rd <= 1'b0; x_we <= 1'b0; valid <= 1'b0; last <= 1'b0;
	end else begin
		if (valid & ce) begin valid <= 1'b0; last <= 1'b0; end
		case (st)
		S_IDLE: if (req & ready & ce) begin
			x_rd <= rw; x_we <= ~rw;
			n  <= 2'd0;
			st <= S_DDR;
		end
		S_DDR: if (done_q) begin
			x_rd <= 1'b0; x_we <= 1'b0;
			if (rw) st <= S_BEAT;
			else begin valid <= 1'b1; last <= 1'b1; st <= S_END; end
		end
		S_BEAT: if (~valid | ce) begin
			valid <= 1'b1;
			word  <= w;
			rdata <= x_dout[{w, 5'd0} +: 32];
			last  <= ~burst | (&n);
			n     <= n + 2'd1;
			if (~burst | (&n)) st <= S_END;
		end
		S_END: if (~valid | ce) st <= S_IDLE;
		endcase
	end
end

endmodule
