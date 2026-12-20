// AP68030 core - sequencer state bodies (included inside the clocked block)
case (state)
`include "core/ap030_exec_a.vh"
`include "core/ap030_exec_b.vh"
`include "core/ap030_exec_c.vh"
default: begin
	// the coprocessor interface (UM Section 10), only with COPRO; without
	// it no coprocessor instruction reaches these states (the decoder
	// takes the F-line exception at dispatch)
	if (COPRO) begin
		case (state)
		`include "core/ap030_exec_cp.vh"
		default: state <= S_FETCH;
		endcase
	end else state <= S_FETCH;
end
endcase
