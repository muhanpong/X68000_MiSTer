module alutb(input [5:0] op, input [1:0] size, input [5:0] cnt, input [31:0] a, b, input [4:0] fin, output [31:0] r0, r1, output [4:0] f0, f1);
ap030_alu      u0 (.clk(1'b0), .ce(1'b1), .op(op), .size(size), .shcnt(cnt), .a(a), .b(b), .flags_in(fin), .result(r0), .flags_out(f0));
ap030_alu_lean u1 (.clk(1'b0), .ce(1'b1), .op(op), .size(size), .shcnt(cnt), .a(a), .b(b), .flags_in(fin), .result(r1), .flags_out(f1));
endmodule
