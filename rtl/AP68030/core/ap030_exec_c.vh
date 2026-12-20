// AP68030 core - states part C: MMU instructions (UM 9.8); the
// coprocessor interface (UM Section 10) is in ap030_exec_cp.vh

//-------------------------------------------------------------- coprocessor response
// the first state of the response dialogue, also where an RTE of a
// coprocessor mid-instruction frame resumes; without COPRO the read
// still runs (and takes the bus error of the absent coprocessor)
S_CP1: begin
	cpu_flt_fline <= 1'b0;
	cir_rd(5'h00, `SZ_W, DW_TMP, S_CP2);
end

//-------------------------------------------------------------- MMU instructions (UM 9.8, PRM)
S_PMMU0: begin
	// F-line with CpID 0: the second word selects the operation.  An
	// encoding the MC68030 does not support takes the F-line exception here,
	// in supervisor mode (UM 9.8; in user mode the dispatch took the
	// privilege violation).  The supported patterns are the formats of the UM
	// 3.3.3 descriptions (PFLUSH, PLOAD, PMOVE, PTEST: their zero bits, the
	// register and mode fields, control alterable EAs); which reserved bits
	// make an encoding unsupported where the UM does not say follows WinUAE
	// (cpummu030.c mmu_op30_pmove/_pload/_pflush/_ptest: PMOVE R/W=1 with FD;
	// table68k MMUOP030: no PC relative or immediate EA field even for the
	// forms without an operand)
	if (ir[8:6] != 3'b000) exc_pre(`VEC_FLINE);
	else case (ext[15:13])
		3'b000: begin
			// PMOVE TT0/TT1
			if (ext[12:11] != 2'b01 || ext[7:0] != 8'd0 || (ext[9] && ext[8]) || !ir_ea_ctrlalt) exc_pre(`VEC_FLINE);
			else begin ea_ret <= ext[9] ? S_PMOVE_WR : S_PMOVE_RD; state <= S_EA; end
		end
		3'b001: begin
			case (ext[12:10])
				3'b000: begin   // PLOAD
					if (ext[8:5] != 4'd0 || !mmu_fc_ok(ext[4:0]) || !ir_ea_ctrlalt) exc_pre(`VEC_FLINE);
					else begin ea_ret <= S_PLOAD; state <= S_EA; end
				end
				3'b001: begin   // PFLUSHA
					if (ext[9:0] != 10'd0 || ir_ea_pcd || ir_ea_pci || ir_ea_imm || ir_ea_bad) exc_pre(`VEC_FLINE);
					else begin op_req <= 1'b1; op_kind <= 3'd4; state <= S_PFLUSH; end
				end
				3'b100: begin   // PFLUSH by function code
					if (ext[9:8] != 2'd0 || !mmu_fc_ok(ext[4:0]) || ir_ea_pcd || ir_ea_pci || ir_ea_imm || ir_ea_bad) exc_pre(`VEC_FLINE);
					else begin op_req <= 1'b1; op_kind <= 3'd5; op_fc <= mmu_fc(ext[4:0], rf_a[2:0]); op_fcmask <= ext[7:5]; state <= S_PFLUSH; end
				end
				3'b110: begin   // PFLUSH by function code and EA
					if (ext[9:8] != 2'd0 || !mmu_fc_ok(ext[4:0]) || !ir_ea_ctrlalt) exc_pre(`VEC_FLINE);
					else begin ea_ret <= S_PFLUSH2; state <= S_EA; end
				end
				default: exc_pre(`VEC_FLINE);
			endcase
		end
		3'b010: begin
			// PMOVE TC / SRP / CRP
			if (!(ext[12:10] == 3'b000 || ext[12:10] == 3'b010 || ext[12:10] == 3'b011) || ext[7:0] != 8'd0 || (ext[9] && ext[8]) || !ir_ea_ctrlalt)
				exc_pre(`VEC_FLINE);
			else begin ea_ret <= ext[9] ? S_PMOVE_WR : S_PMOVE_RD; state <= S_EA; end
		end
		3'b011: begin
			// PMOVE MMUSR (no FD bit)
			if (ext[12:10] != 3'b000 || ext[8:0] != 9'd0 || !ir_ea_ctrlalt) exc_pre(`VEC_FLINE);
			else begin ea_ret <= ext[9] ? S_PMOVE_WR : S_PMOVE_RD; state <= S_EA; end
		end
		3'b100: begin
			// PTEST
			if (!mmu_fc_ok(ext[4:0]) || !ir_ea_ctrlalt || (ext[8] && ext[12:10] == 3'd0)) exc_pre(`VEC_FLINE);
			else begin ea_ret <= S_PTEST; state <= S_EA; end
		end
		default: exc_pre(`VEC_FLINE);
	endcase
end
S_PLOAD: begin
	op_req <= 1'b1; op_kind <= {2'b00, ~ext[9]}; op_la <= ea; op_fc <= mmu_fc(ext[4:0], rf_a[2:0]);
	state <= S_PFLUSH;
end
S_PFLUSH: begin
	if (op_done) begin
		// translations changed: refill (UM 12.7.1)
		flush_req = 1'b1; flush_pc = scan_pc;
		trace_pend <= tr_t1;
		state <= S_FETCH;
	end
end
S_PFLUSH2: begin
	// PFLUSH fc,#mask,<ea>: the EA is ready
	op_req <= 1'b1; op_kind <= 3'd6; op_la <= ea;
	op_fc <= mmu_fc(ext[4:0], rf_a[2:0]); op_fcmask <= ext[7:5];
	state <= S_PFLUSH;
end
S_PTEST: begin
	op_req <= 1'b1; op_kind <= {2'b01, ~ext[9]}; op_level <= ext[12:10]; op_la <= ea; op_fc <= mmu_fc(ext[4:0], rf_a[2:0]);
	state <= S_PTEST2;
end
S_PTEST2: begin
	if (op_done) begin
		if (ext[8]) wreg({1'b1, ext[7:5]}, op_desc_addr);
		finish;
	end
end
S_PMOVE_RD: begin
	// memory to MMU register
	case (ext[15:13])
		3'b011: rd(ea, `SZ_W, DW_TMP, S_PMOVE_RD3);
		3'b010: begin
			if (ext[12:10] == 3'b000) rd(ea, `SZ_L, DW_TMP, S_PMOVE_RD3);
			else rd(ea, `SZ_L, DW_TMP, S_PMOVE_RD2);
		end
		default: rd(ea, `SZ_L, DW_TMP, S_PMOVE_RD3);
	endcase
end
S_PMOVE_RD2: rd(ea + 32'd4, `SZ_L, DW_TMP2, S_PMOVE_RD3);
S_PMOVE_RD3: begin
	reg_we <= 1'b1;
	reg_fd <= ext[8];
	case (ext[15:13])
		3'b000: begin reg_sel <= ext[10] ? 3'd4 : 3'd3; reg_wdata_lo <= tmp; end
		3'b010: begin
			reg_sel <= (ext[12:10] == 3'b000) ? 3'd0 : (ext[12:10] == 3'b010) ? 3'd1 : 3'd2;
			reg_wdata_hi <= tmp; reg_wdata_lo <= (ext[12:10] == 3'b000) ? tmp : tmp2;
		end
		default: begin reg_sel <= 3'd5; reg_wdata_lo <= tmp; end
	endcase
	sub <= 8'd1;
	state <= S_PMOVE_FIN;
end
S_PMOVE_FIN: begin
	// the MMU reports a configuration error in the second clock after the write
	if (sub[0]) sub <= 8'd0;
	else if (cfg_err) exc_go(`VEC_MMUCONF, `FMT_SIXWORD, scan_pc, pc_i);
	else if (ext[15:13] == 3'b011) finish;
	else begin
		flush_req = 1'b1; flush_pc = scan_pc;       // translation may have changed: refill
		trace_pend <= tr_t1;
		state <= S_FETCH;
	end
end
S_PMOVE_WR: begin
	// MMU register to memory
	case (ext[15:13])
		3'b000: begin finish; wr(ea, `SZ_L, ext[10] ? tt1 : tt0, S_FETCH); end
		3'b011: begin finish; wr(ea, `SZ_W, {16'd0, mmusr}, S_FETCH); end
		default: begin
			if (ext[12:10] == 3'b000) begin finish; wr(ea, `SZ_L, tc, S_FETCH); end
			else begin
				wr(ea, `SZ_L, (ext[12:10] == 3'b010) ? srp_hi : crp_hi, S_PMOVE_WR2);
			end
		end
	endcase
end
S_PMOVE_WR2: begin finish; wr(ea + 32'd4, `SZ_L, (ext[12:10] == 3'b010) ? srp_lo : crp_lo, S_FETCH); end
