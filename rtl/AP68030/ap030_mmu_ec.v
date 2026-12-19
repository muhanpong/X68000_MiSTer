//--------------------------------------------------------------------------//
// AP68030 - MC68030 compatible CPU                                         //
//                                                                          //
// ap030_mmu_ec.v - MC68EC030 access control unit in place of the MMU       //
//                                                                          //
// The MC68EC030 has no address translation: the ATC and the table search   //
// engine are left out and every logical address is the physical address.  //
// TT0/TT1 (the EC030's AC0/AC1) still select transparent regions and their //
// CI bit still inhibits the caches.  PMOVE to TC, SRP, CRP and MMUSR       //
// stores the value and has no other effect (no configuration exception),  //
// so software that enables a translation table and checks whether it took //
// (as the X68030's IPLROM 1.3 does) finds no MMU.  PLOAD and PFLUSH do     //
// nothing; PTEST sets MMUSR T when TT0 or TT1 match, else clears it.       //
//                                                                          //
// The ports are those of ap030_mmu; ap030_memsys picks one by its EC030    //
// parameter.                                                               //
//--------------------------------------------------------------------------//

`include "ap030_defs.svh"

module ap030_mmu_ec
(
	input             clk,
	input             ce,
	input             rst,

	input      [31:0] tr_la,
	input       [2:0] tr_fc,
	input             tr_rw,
	input             tr_rmc,
	input             mmudis,
	output            tr_ok,
	output            tr_fault,
	output            tr_walk,
	output     [31:0] tr_pa,
	output            tr_ci,
	input             tr_use,

	input             walk_req,
	input      [31:0] walk_la,
	input       [2:0] walk_fc,
	input             walk_rw,
	input             walk_rmc,
	output reg        walk_done,

	input             op_req,
	input       [2:0] op_kind,
	input       [2:0] op_level,
	input      [31:0] op_la,
	input       [2:0] op_fc,
	input       [2:0] op_fcmask,
	output reg        op_done,
	output reg [31:0] op_desc_addr,
	input             wpend,

	input             reg_we,
	input       [2:0] reg_sel,
	input      [31:0] reg_wdata_hi,
	input      [31:0] reg_wdata_lo,
	input             reg_fd,
	output reg        cfg_err,
	output reg [31:0] tc,
	output reg [31:0] srp_hi, srp_lo,
	output reg [31:0] crp_hi, crp_lo,
	output reg [31:0] tt0, tt1,
	output reg [15:0] mmusr,

	output reg        w_req,
	output reg [31:0] w_addr,
	output reg        w_rw,
	output reg [31:0] w_wdata,
	input             w_ack,
	input      [31:0] w_rdata,
	input             w_berr,
	output            w_active,
	output            busy
);

// transparent translation match (UM 9.3), as in ap030_mmu
function tt_match;
	input [31:0] t;
	input [31:0] la;
	input [2:0]  fc;
	input        rw;
	input        rmc;
	begin
		tt_match = t[15] &&
		           ((la[31:24] | t[23:16]) == (t[31:24] | t[23:16])) &&
		           ((fc | t[2:0]) == (t[6:4] | t[2:0])) &&
		           (t[8] ? 1'b1 : (!rmc && (rw == t[9])));
	end
endfunction

wire tr_tt0 = tt_match(tt0, tr_la, tr_fc, tr_rw, tr_rmc);
wire tr_tt1 = tt_match(tt1, tr_la, tr_fc, tr_rw, tr_rmc);
wire tr_tt  = (tr_tt0 | tr_tt1) && (tr_fc != `FC_CPU_SPACE);

assign tr_ok    = 1'b1;
assign tr_fault = 1'b0;
assign tr_walk  = 1'b0;
assign tr_pa    = tr_la;
assign tr_ci    = tr_tt && ((tr_tt0 & tt0[10]) | (tr_tt1 & tt1[10]));

assign w_active = 1'b0;
assign busy     = 1'b0;

// PTEST: T when TT0 or TT1 match the tested address (reads and writes as
// the instruction says, no read-modify-write)
wire op_tt = (tt_match(tt0, op_la, op_fc, ~op_kind[0], 1'b0) |
              tt_match(tt1, op_la, op_fc, ~op_kind[0], 1'b0)) && (op_fc != `FC_CPU_SPACE);

always @(posedge clk) if (ce) begin
	cfg_err   <= 1'b0;
	walk_done <= walk_req;
	op_done   <= 1'b0;
	if (rst) begin
		tc[31] <= 1'b0; tt0[15] <= 1'b0; tt1[15] <= 1'b0;
	end else begin
		if (reg_we) begin
			case (reg_sel)
				3'd0: tc <= reg_wdata_lo & 32'h83FF_FFFF;
				3'd1: begin srp_hi <= reg_wdata_hi & 32'hFFFF_0003; srp_lo <= reg_wdata_lo & 32'hFFFF_FFF0; end
				3'd2: begin crp_hi <= reg_wdata_hi & 32'hFFFF_0003; crp_lo <= reg_wdata_lo & 32'hFFFF_FFF0; end
				3'd3: tt0 <= reg_wdata_lo & 32'hFFFF_8777;
				3'd4: tt1 <= reg_wdata_lo & 32'hFFFF_8777;
				default: mmusr <= reg_wdata_lo[15:0] & 16'hEE47;
			endcase
		end
		if (op_req) begin
			op_done <= 1'b1;
			if (op_kind == 3'd2 || op_kind == 3'd3)
				mmusr <= op_tt ? 16'h0040 : 16'h0000;
		end
	end
end

initial begin
	tc = 32'd0; srp_hi = 32'd0; srp_lo = 32'd0; crp_hi = 32'd0; crp_lo = 32'd0;
	tt0 = 32'd0; tt1 = 32'd0; mmusr = 16'd0;
	walk_done = 1'b0; op_done = 1'b0; cfg_err = 1'b0; op_desc_addr = 32'd0;
	w_req = 1'b0; w_addr = 32'd0; w_rw = 1'b1; w_wdata = 32'd0;
end

endmodule
