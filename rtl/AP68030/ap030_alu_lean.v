//--------------------------------------------------------------------------//
// AP68030 - MC68030 compatible CPU                                         //
//                                                                          //
// ap030_alu_lean.v - ap030_alu in fewer LUTs (LEAN 1, the X68030MMU build) //
//                                                                          //
// The same results and flags for every operation, with one adder for all   //
// of ADD, SUB, CMP and NEG and one rotator for every shift and rotate.     //
// ROXL and ROXR go one bit a clock: the core (S_GEN_EXEC) repeats them,    //
// and a count above 1 gives here what a count of 1 does.                   //
// sim/alu compares the two.                                                //
//--------------------------------------------------------------------------//

`include "ap030_defs.svh"

module ap030_alu_lean
(
	input             clk,
	input             ce,          // clock enable: the core advances on enabled rising edges
	input       [5:0] op,
	input       [1:0] size,
	input       [5:0] shcnt,
	input      [31:0] a,
	input      [31:0] b,
	input       [4:0] flags_in,
	output reg [31:0] result,
	output reg  [4:0] flags_out
);

wire f_x = flags_in[4];
wire f_z = flags_in[2];

wire        addr_op  = (op == `ALU_ADDA) || (op == `ALU_SUBA) || (op == `ALU_CMPA);
wire [1:0]  eff_size = addr_op ? `SZ_L : size;
wire [5:0]  nbits    = (eff_size == `SZ_B) ? 6'd8 : (eff_size == `SZ_W) ? 6'd16 : 6'd32;
wire [31:0] szmask   = (eff_size == `SZ_B) ? 32'h0000_00FF : (eff_size == `SZ_W) ? 32'h0000_FFFF : 32'hFFFF_FFFF;
wire [31:0] am = a & szmask;
wire [31:0] bm = b & szmask;
wire        a_msb = (eff_size == `SZ_B) ? a[7] : (eff_size == `SZ_W) ? a[15] : a[31];
wire        b_msb = (eff_size == `SZ_B) ? b[7] : (eff_size == `SZ_W) ? b[15] : b[31];

function msb_of;
	input [31:0] r;
	begin
		msb_of = (eff_size == `SZ_B) ? r[7] : (eff_size == `SZ_W) ? r[15] : r[31];
	end
endfunction
function zero_of;
	input [31:0] r;
	begin
		zero_of = ((r & szmask) == 32'd0);
	end
endfunction

//---------------------------------------------------------------------------
// one adder / subtractor for ADD*, SUB*, CMP*, NEG*
//---------------------------------------------------------------------------
wire        is_neg  = (op == `ALU_NEG) || (op == `ALU_NEGX);
wire        is_sub  = is_neg || (op == `ALU_SUB) || (op == `ALU_SUBX) || (op == `ALU_SUBA) || (op == `ALU_CMP) || (op == `ALU_CMPA);
wire        ext_op  = (op == `ALU_ADDX) || (op == `ALU_SUBX) || (op == `ALU_NEGX);
wire [31:0] as_x    = is_neg ? 32'd0 : bm;
wire [31:0] as_y    = is_neg ? bm : am;
wire [33:0] as_full = {1'b0, as_x, 1'b1} + {{1'b0, as_y} ^ {33{is_sub}}, is_sub ^ (ext_op & f_x)};
wire [32:0] as_sum  = as_full[33:1];
wire        as_c    = (eff_size == `SZ_B) ? as_sum[8] : (eff_size == `SZ_W) ? as_sum[16] : as_sum[32];
wire        as_msb  = msb_of(as_sum[31:0]);
wire        as_v    = is_neg ? (b_msb & as_msb) : is_sub ? ((a_msb != b_msb) && (as_msb == a_msb)) : ((a_msb == b_msb) && (as_msb != a_msb));

//---------------------------------------------------------------------------
// BCD (byte only; SBCD and NBCD share the decimal subtractor)
//---------------------------------------------------------------------------
// ABCD: b + a + X with decimal correction
wire [4:0] abcd_lo   = {1'b0, b[3:0]} + {1'b0, a[3:0]} + {4'd0, f_x};
wire [9:0] abcd_raw  = {2'd0, b[7:0]} + {2'd0, a[7:0]} + {9'd0, f_x} + ((abcd_lo > 5'd9) ? 10'd6 : 10'd0);
wire       abcd_c    = (abcd_raw[9:4] > 6'd9);
wire [9:0] abcd_res  = abcd_raw + (abcd_c ? 10'h60 : 10'd0);
// SBCD (b - a - X) / NBCD (0 - b - X)
wire [7:0] sbcd_a    = (op == `ALU_NBCD) ? b[7:0] : a[7:0];
wire [7:0] sbcd_b    = (op == `ALU_NBCD) ? 8'd0   : b[7:0];
wire       sbcd_lb   = ({1'b0, sbcd_b[3:0]} < ({1'b0, sbcd_a[3:0]} + {4'd0, f_x}));
wire [9:0] sbcd_raw  = {2'd0, sbcd_b} - {2'd0, sbcd_a} - {9'd0, f_x};
wire [9:0] sbcd_cor  = sbcd_raw - (sbcd_lb ? 10'd6 : 10'd0);
wire [9:0] sbcd_res  = sbcd_cor - (sbcd_raw[9] ? 10'h60 : 10'd0);
wire       sbcd_c    = sbcd_cor[9];

//---------------------------------------------------------------------------
// shifter: one 32-bit rotator on the operand repeated to 32 bits, and one
// mask.  ROXL/ROXR go one bit a clock (S_GEN_EXEC counts), so a count above
// 1 does here what a count of 1 does.
//---------------------------------------------------------------------------
wire        sh_left  = (op == `ALU_ASL) || (op == `ALU_LSL) || (op == `ALU_ROL) || (op == `ALU_ROXL);
wire        sh_rot   = (op == `ALU_ROL) || (op == `ALU_ROR);
wire        sh_rox   = (op == `ALU_ROXL) || (op == `ALU_ROXR);
wire        sh_fill  = (op == `ALU_ASR) && b_msb;
wire [31:0] sh_rep   = (size == `SZ_B) ? {4{b[7:0]}} : (size == `SZ_W) ? {2{b[15:0]}} : b;
wire  [4:0] sh_n     = sh_rox ? {4'd0, |shcnt} : shcnt[4:0];
wire  [4:0] sh_amt   = sh_left ? 5'd0 - sh_n : sh_n;
wire [31:0] sh_r0    = sh_amt[0] ? {sh_rep[0], sh_rep[31:1]}   : sh_rep;
wire [31:0] sh_r1    = sh_amt[1] ? {sh_r0[1:0], sh_r0[31:2]}   : sh_r0;
wire [31:0] sh_r2    = sh_amt[2] ? {sh_r1[3:0], sh_r1[31:4]}   : sh_r1;
wire [31:0] sh_r3    = sh_amt[3] ? {sh_r2[7:0], sh_r2[31:8]}   : sh_r2;
wire [31:0] sh_q     = sh_amt[4] ? {sh_r3[15:0], sh_r3[31:16]} : sh_r3;
wire        sh_0     = (shcnt == 6'd0);
wire        sh_ge    = (size == `SZ_B) ? |shcnt[5:3] : (size == `SZ_W) ? |shcnt[5:4] : shcnt[5];
wire        sh_gt    = sh_ge && (shcnt != nbits);
// ones below bit sh_t: the bits a left shift clears, or a right shift keeps
wire  [5:0] sh_t     = sh_left ? shcnt : sh_ge ? 6'd0 : nbits - shcnt;
reg  [31:0] sh_th;
integer     shi;
always @* for (shi = 0; shi < 32; shi = shi + 1) sh_th[shi] = (shi[5:0] < sh_t);
wire [31:0] sh_keep  = sh_rot ? 32'hFFFF_FFFF : sh_rox ? ~sh_xbit : (sh_th ^ {32{sh_left}});
wire [31:0] sh_xbit  = sh_0 ? 32'd0 : (op == `ALU_ROXL) ? 32'd1 :
                       (size == `SZ_B) ? 32'h0000_0080 : (size == `SZ_W) ? 32'h0000_8000 : 32'h8000_0000;
wire [31:0] sh_result = ((sh_q & sh_keep) | (~sh_keep & {32{sh_rox ? f_x : sh_fill}})) & szmask;
wire        sh_out   = sh_left ? sh_q[0] : msb_of(sh_q);          // the last bit out
wire        sh_c     = sh_0 ? (sh_rox & f_x) : (sh_gt && !sh_rot && !sh_rox) ? sh_fill : sh_out;
wire        sh_x     = (sh_rot || sh_0) ? f_x : sh_c;
wire        sh_v     = (op == `ALU_ASL) && !sh_0 &&
                       (sh_ge ? (bm != 32'd0) : ((((sh_q ^ {32{b_msb}}) & sh_th) != 32'd0) || (msb_of(sh_q) != b_msb)));
wire  [4:0] sh_flags = {sh_x, msb_of(sh_result), sh_result == 32'd0, sh_v, sh_c};

//---------------------------------------------------------------------------
// bit operations: a holds the bit number, already reduced modulo 8 or 32
//---------------------------------------------------------------------------
wire [31:0] bit_mask = 32'd1 << a[4:0];
wire        bit_set  = |(b & bit_mask);

wire [31:0] ext_res  = (size == `SZ_W) ? {16'd0, {8{b[7]}}, b[7:0]} : {{16{b[15]}}, b[15:0]};

always @* begin
	result    = bm;
	flags_out = flags_in;
	case (op)
		`ALU_MOVE, `ALU_TST: begin
			result = am;
			flags_out = {f_x, msb_of(am), zero_of(am), 1'b0, 1'b0};
		end
		`ALU_MOVEA: begin
			result = a;
		end
		`ALU_ADD, `ALU_ADDA, `ALU_SUB, `ALU_SUBA, `ALU_NEG: begin
			result = as_sum[31:0] & szmask;
			flags_out = {as_c, as_msb, zero_of(as_sum[31:0]), as_v, as_c};
		end
		`ALU_ADDX, `ALU_SUBX, `ALU_NEGX: begin
			result = as_sum[31:0] & szmask;
			flags_out = {as_c, as_msb, f_z & zero_of(as_sum[31:0]), as_v, as_c};
		end
		`ALU_CMP, `ALU_CMPA: begin
			result = bm;
			flags_out = {f_x, as_msb, zero_of(as_sum[31:0]), as_v, as_c};
		end
		`ALU_AND: begin
			result = bm & am;
			flags_out = {f_x, msb_of(bm & am), zero_of(bm & am), 1'b0, 1'b0};
		end
		`ALU_OR: begin
			result = bm | am;
			flags_out = {f_x, msb_of(bm | am), zero_of(bm | am), 1'b0, 1'b0};
		end
		`ALU_EOR: begin
			result = bm ^ am;
			flags_out = {f_x, msb_of(bm ^ am), zero_of(bm ^ am), 1'b0, 1'b0};
		end
		`ALU_NOT: begin
			result = (~bm) & szmask;
			flags_out = {f_x, msb_of(~bm), zero_of(~bm), 1'b0, 1'b0};
		end
		`ALU_CLR: begin
			result = 32'd0;
			flags_out = {f_x, 1'b0, 1'b1, 1'b0, 1'b0};
		end
		`ALU_EXT: begin
			result = ext_res;
			flags_out = {f_x, msb_of(ext_res), zero_of(ext_res), 1'b0, 1'b0};
		end
		`ALU_EXTB: begin
			result = {{24{b[7]}}, b[7:0]};
			flags_out = {f_x, b[7], (b[7:0] == 8'd0), 1'b0, 1'b0};
		end
		`ALU_SWAP: begin
			result = {b[15:0], b[31:16]};
			flags_out = {f_x, b[15], (b == 32'd0), 1'b0, 1'b0};
		end
		`ALU_TAS: begin
			result = {24'd0, 1'b1, b[6:0]};
			flags_out = {f_x, b[7], (b[7:0] == 8'd0), 1'b0, 1'b0};
		end
		`ALU_ABCD: begin
			result = {24'd0, abcd_res[7:0]};
			flags_out = {abcd_c, abcd_res[7], f_z & (abcd_res[7:0] == 8'd0), 1'b0, abcd_c};
		end
		`ALU_SBCD, `ALU_NBCD: begin
			result = {24'd0, sbcd_res[7:0]};
			flags_out = {sbcd_c, sbcd_res[7], f_z & (sbcd_res[7:0] == 8'd0), 1'b0, sbcd_c};
		end
		`ALU_ASL, `ALU_ASR, `ALU_LSL, `ALU_LSR, `ALU_ROL, `ALU_ROR, `ALU_ROXL, `ALU_ROXR: begin
			result = sh_result;
			flags_out = sh_flags;
		end
		`ALU_BTST: begin
			result = bm;
			flags_out = {f_x, flags_in[3], ~bit_set, flags_in[1], flags_in[0]};
		end
		`ALU_BCHG: begin
			result = (bm ^ bit_mask) & szmask;
			flags_out = {f_x, flags_in[3], ~bit_set, flags_in[1], flags_in[0]};
		end
		`ALU_BCLR: begin
			result = bm & ~bit_mask;
			flags_out = {f_x, flags_in[3], ~bit_set, flags_in[1], flags_in[0]};
		end
		`ALU_BSET: begin
			result = (bm | bit_mask) & szmask;
			flags_out = {f_x, flags_in[3], ~bit_set, flags_in[1], flags_in[0]};
		end
		default: ;
	endcase
end

endmodule
