// SPDX-License-Identifier: GPL-3.0-or-later
// Models of the sprite layer's Quartus RAMs: registered addresses,
// unregistered outputs, old data when a location is read as it is written.
module pcgram(input [13:0] address_a, address_b, input clock_a, clock_b, input [7:0] data_a, data_b,
	input wren_a, wren_b, output reg [7:0] q_a, q_b);
	reg [7:0] m[0:16383];
	always @(posedge clock_a) begin q_a <= m[address_a]; if (wren_a) m[address_a] <= data_a; end
	always @(posedge clock_b) q_b <= m[address_b];
endmodule
module sprreg(input [6:0] address_a, address_b, input clock_a, clock_b, input [7:0] data_a, data_b,
	input wren_a, wren_b, output reg [7:0] q_a, q_b);
	reg [7:0] m[0:127];
	always @(posedge clock_a) begin q_a <= m[address_a]; if (wren_a) m[address_a] <= data_a; end
	always @(posedge clock_b) q_b <= m[address_b];
endmodule
module bgvram(input [7:0] data, input [12:0] rdaddress, input rdclock, input [12:0] wraddress,
	input wrclock, wren, output reg [7:0] q);
	reg [7:0] m[0:8191];
	always @(posedge wrclock) if (wren) m[wraddress] <= data;
	always @(posedge rdclock) q <= m[rdaddress];
endmodule
module slinebuf(input clock, input [7:0] data, input [8:0] rdaddress, wraddress, input wren, output reg [7:0] q);
	reg [7:0] m[0:511];
	always @(posedge clock) begin q <= m[rdaddress]; if (wren) m[wraddress] <= data; end
endmodule
