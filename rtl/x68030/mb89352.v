//--------------------------------------------------------------------------//
// mb89352.v - the X68030's built-in SCSI controller (Fujitsu MB89352 SPC)  //
//                                                                          //
// The SPC sits at $E96020-$E9603F, one register on each odd byte:          //
//   $21 BDID  $23 SCTL  $25 SCMD  $29 INTS  $2B PSNS/SDGC  $2D SSTS        //
//   $2F SERR  $31 PCTL  $33 MBC   $35 DREG  $37 TEMP                       //
//   $39 TCH   $3B TCM   $3D TCL                                            //
// It is always the initiator: the X68030 is never selected as a target     //
// and nothing reselects it, so the target-mode parts of the chip (SE, RE,  //
// Transfer Pause, the SL and RS interrupts) are left out.                  //
//                                                                          //
// The behaviour follows what the X68030's IPL ROM (1.3) SCSI driver uses,  //
// with pix68k's model (src/x68k/spc.cpp) and the MB89352 data sheet as the //
// reference:                                                               //
//                                                                          //
// * Select: TEMP holds the initiator's and the target's ID bits and goes   //
//   on the data bus with SEL.  Arbitration always wins (one initiator).    //
//   The target answers with BSY: Command Complete.  No answer within       //
//   TCH:TCM x 512 SPC clocks (102.4 us each at 5 MHz): Time Out, with SEL  //
//   still on the bus, the counter at 0 and SPC Busy still on.  Clearing    //
//   Time Out with the counter at 0 lets SEL go; with a new time in the     //
//   counter, the SPC waits again (the driver writes TEMP = 0 and $000258   //
//   there).  A time of 0 waits for ever.                                   //
// * Manual transfer (Set ACK / Reset ACK): the driver moves command,       //
//   status and message bytes itself.  Output bytes are TEMP; for input,    //
//   TEMP reads the byte on the bus, the one latched at Set ACK while ACK   //
//   is out.                                                                //
// * Hardware transfer (Transfer): the bytes of the PCTL phase go through   //
//   the 8-byte FIFO (DREG) under REQ/ACK, the counter counting them.  The  //
//   end with the counter at 0 (Command Complete) is reported only once the //
//   FIFO has been read empty, so the driver's "FIFO full / read 8 bytes"   //
//   loop sees every byte.  The target in another phase (Service Required)  //
//   is reported once the FIFO is not full: that loop then has its last     //
//   eight bytes, and one to seven left over, which it would wait on for    //
//   ever, do not keep the end from it.  ATN drops before the last Message  //
//   Out byte; ACK stays out after the last Message In byte until Reset     //
//   ACK.                                                                   //
// * DREG waits: DTACK of a DREG access waits for DREQ (data in the FIFO    //
//   to read, room to write).  The IPL runs DMAC channel 1 in auto-request  //
//   mode and relies on that wait (the reference driver's note: the SPC's   //
//   DREQ does not reach REQ1 on the X68000), so with PT = 0 a DREG access  //
//   holds iowait until the FIFO is ready.  A long stall (no data will      //
//   come) ends the wait after WAITMAX clocks, the access reading $00, so a //
//   lost transfer cannot hang the bus.  The X68030's IPL also has a burst  //
//   mode (SRAM $ED0070 bit 5) that runs the DMAC on REQ1 (external         //
//   request); dreq drives it.                                              //
// * Interrupt: level 1, vector $6C (the top level merges it with the IOC), //
//   wanted while INTS has Reset Condition, or any bit with SCTL IE set.    //
//   A write to INTS drops the line until the next ce, so bits still set    //
//   give the edge-latched level-1 input a new edge.                        //
//                                                                          //
// One clock domain: the CPU-side register accesses and the SCSI handshake  //
// run on clk; ce (the 10 MHz sys_ce) only paces the selection timer.  The  //
// target (rtl/diskemu/sasidev.vhd) runs on the same clock.                 //
//--------------------------------------------------------------------------//

module mb89352 #(
	parameter TICK    = 1024,		// ce pulses per 512 SPC clocks (102.4 us)
	parameter WAITMAX = 22'h3fffff	// clocks a DREG access may wait (about 100 ms)
)(
	input            clk,
	input            ce,
	input            rstn,

	// X68000 bus (odd bytes $E96021-$E9603F)
	input            cs,
	input      [3:0] addr,		// A4-A1
	input            rd,		// read cycle of the low byte
	input            wr,		// write cycle of the low byte
	input      [7:0] wdat,
	output reg [7:0] rdat,
	output           doe,
	output           iowait,
	output           irq,
	output           dreq,		// to DMAC REQ1 (used in the X68030's burst mode)

	// SCSI bus, initiator side
	output     [7:0] dout,
	input      [7:0] din,
	output           sel_o,
	output           atn_o,
	output           ack_o,
	output           rst_o,
	input            bsy,
	input            req,
	input            io,
	input            cd,
	input            msg
);

localparam R_BDID = 4'd0,  R_SCTL = 4'd1,  R_SCMD = 4'd2,  R_INTS = 4'd4,
           R_PSNS = 4'd5,  R_SSTS = 4'd6,  R_SERR = 4'd7,  R_PCTL = 4'd8,
           R_MBC  = 4'd9,  R_DREG = 4'd10, R_TEMP = 4'd11, R_TCH  = 4'd12,
           R_TCM  = 4'd13, R_TCL  = 4'd14;

// INTS bits
localparam I_DC = 5, I_CC = 4, I_SR = 3, I_TO = 2, I_RC = 0;
// phases (MSG, C/D, I/O)
localparam PH_MSGOUT = 3'd6, PH_MSGIN = 3'd7;

// ---- the bus as the SPC sees it (registered; the target is synchronous)
reg  [7:0] s_din;
reg        s_bsy, s_req, s_io, s_cd, s_msg;
wire [2:0] s_phase = {s_msg, s_cd, s_io};

always @(posedge clk) begin
	s_din <= din;
	s_bsy <= bsy;
	s_req <= req;
	s_io  <= io;
	s_cd  <= cd;
	s_msg <= msg;
end

// ---- registers
reg  [2:0]  bdid;
reg  [7:0]  sctl, scmd, ints, pctl, temp;
reg  [23:0] tc;
reg  [7:0]  tin;		// input byte held while ACK is out (manual transfer)
reg  [7:0]  odat;		// output byte on the bus during a hardware transfer
reg         connected;	// initiator, target holding BSY
reg         selwait;	// Select running: SEL on the bus
reg         selinf;		// ... with no time limit
reg         ack, ackhold, atn;
reg         xfer, xin;	// hardware transfer running; its direction (target to SPC)
reg  [7:0]  pend;		// end of transfer, reported when the FIFO is read empty (SR: not full)
reg  [15:0] tick;		// selection timer prescaler (ce pulses)

// FIFO
(* ramstyle = "logic" *)	// 8 bytes: registers, not two RAM blocks
reg  [7:0]  fifo [0:7];
reg  [2:0]  wp, rp;
reg  [3:0]  fcnt;
wire        fempty = (fcnt == 4'd0);
wire        ffull  = fcnt[3];

wire rstbus = scmd[4] & ~sctl[7];	// RST on the bus while SCMD RO is set

// ---- CPU accesses: act at the end of the cycle (address and data latched)
wire acc_rd = cs & rd;
wire acc_wr = cs & wr;
reg        acc_rd_d, acc_wr_d;
reg  [3:0] a_l;
reg  [7:0] d_l;

always @(posedge clk) begin
	acc_rd_d <= acc_rd;
	acc_wr_d <= acc_wr;
	if (acc_rd | acc_wr) a_l <= addr;
	if (acc_wr) d_l <= wdat;
end

wire rd_end = acc_rd_d & ~acc_rd;
wire wr_end = acc_wr_d & ~acc_wr;

// DREG wait (DTACK from DREQ)
wire dreq_rd = ~fempty;
wire dreq_wr = xfer & ~xin & ~ffull;
reg  [21:0] wcnt;
wire waitreq = cs & (addr == R_DREG) & ~scmd[2] &
               ((rd & ~dreq_rd) | (wr & ~dreq_wr));
assign iowait = waitreq & (wcnt != WAITMAX);
assign dreq   = ~scmd[2] & (xin ? dreq_rd : dreq_wr);

always @(posedge clk or negedge rstn) begin
	if (!rstn) wcnt <= 22'd0;
	else if (!waitreq) wcnt <= 22'd0;
	else if (wcnt != WAITMAX) wcnt <= wcnt + 22'd1;
end

// ---- read data
wire [7:0] psns = {s_req, ack, atn, selwait, s_bsy, s_phase};
// SPC Busy stays on while SEL is out, a Time Out pending included, as the IPL
// expects: after clearing Time Out with the counter at 0 it waits for Busy to
// go off, and its Select loop reads INTS, then SSTS, and selects again when it
// finds neither an interrupt nor Busy, clearing INTS on the way. With Busy
// dropping at the Time Out, a Time Out landing between those two reads was
// cleared that way and the wait ran another TCH:TCM (256 ms for the IPL).
// A transfer goes on until its end is reported; bytes left in the FIFO after
// that keep nothing busy (the IPL waits for that before its next Select), and
// the next Transfer drops them.
wire       tbusy = xfer | (pend != 8'h00);
wire       sbusy = tbusy | selwait;
wire       strip = tbusy | (connected & s_req & ~ack);
wire [7:0] ssts = {connected, 1'b0, sbusy, strip, rstbus, tc == 24'd0, ffull, fempty};
wire [7:0] tempr = (connected & s_io & ack)   ? tin :
                   (connected & s_io & s_req) ? s_din : temp;

always @(*) begin
	case (addr)
	R_BDID:  rdat = 8'd1 << bdid;
	R_SCTL:  rdat = sctl;
	R_SCMD:  rdat = scmd;
	R_INTS:  rdat = ints;
	R_PSNS:  rdat = psns;
	R_SSTS:  rdat = ssts;
	R_SERR:  rdat = 8'h00;
	R_PCTL:  rdat = pctl;
	R_MBC:   rdat = {4'h0, tc[3:0]};
	R_DREG:  rdat = fempty ? 8'h00 : fifo[rp];
	R_TEMP:  rdat = tempr;
	R_TCH:   rdat = tc[23:16];
	R_TCM:   rdat = tc[15:8];
	R_TCL:   rdat = tc[7:0];
	default: rdat = 8'hff;
	endcase
end
assign doe = acc_rd;

// After a write to INTS, irq stays low until the next ce: the core latches
// level 1 on a rising edge, so bits still set (or set meanwhile) after the
// handler's write raise it anew, as a level would re-interrupt after RTE.
reg ilow;
always @(posedge clk or negedge rstn) begin
	if (!rstn) ilow <= 1'b0;
	else if (wr_end && a_l == R_INTS) ilow <= 1'b1;
	else if (ce) ilow <= 1'b0;
end

assign irq = ~ilow & ~sctl[7] & (ints[I_RC] | ((ints != 8'h00) & sctl[0]));

// ---- bus outputs
assign sel_o = selwait;
assign atn_o = atn;
assign ack_o = ack;
assign rst_o = rstbus;
assign dout  = (xfer & ~xin) ? odat : temp;

// ---- the SPC
reg  [3:0] fcnt_n;
reg  [7:0] ints_n, pend_n;
reg        push, pop, fclr;
reg  [7:0] pushd;

always @(posedge clk or negedge rstn) begin
	if (!rstn) begin
		bdid <= 3'd0;
		sctl <= 8'h80;			// reset and disabled until the driver says
		scmd <= 8'h00;
		ints <= 8'h00;
		pctl <= 8'h00;
		temp <= 8'h00;
		tc   <= 24'd0;
		tin  <= 8'h00;
		odat <= 8'h00;
		connected <= 1'b0;
		selwait <= 1'b0;
		selinf <= 1'b0;
		ack <= 1'b0;
		ackhold <= 1'b0;
		atn <= 1'b0;
		xfer <= 1'b0;
		xin <= 1'b0;
		pend <= 8'h00;
		tick <= 16'd0;
		wp <= 3'd0;
		rp <= 3'd0;
		fcnt <= 4'd0;
	end else begin
		ints_n = ints;
		pend_n = pend;
		push = 1'b0;
		pop = 1'b0;
		fclr = 1'b0;
		pushd = s_din;

		// --- selection timer
		if (selwait & ~selinf & ~ints[I_TO]) begin
			if (ce) begin
				if (tick == TICK - 1) begin
					tick <= 16'd0;
					if (tc[23:8] == 16'd1 || tc[23:8] == 16'd0) begin
						tc <= 24'd0;
						ints_n[I_TO] = 1'b1;
					end else
						tc[23:8] <= tc[23:8] - 16'd1;
				end else
					tick <= tick + 16'd1;
			end
		end else
			tick <= 16'd0;

		// --- target answered the selection
		if (selwait & s_bsy) begin
			selwait <= 1'b0;
			connected <= 1'b1;
			ints_n[I_CC] = 1'b1;
		end

		// --- bus free: the target let BSY go
		if (connected & ~s_bsy) begin
			connected <= 1'b0;
			ack <= 1'b0;
			ackhold <= 1'b0;
			atn <= 1'b0;
			xfer <= 1'b0;
			if (pctl[7]) ints_n[I_DC] = 1'b1;
		end

		// --- hardware transfer
		if (xfer & connected & s_bsy) begin
			if (!ack) begin
				if (tc == 24'd0) begin
					xfer <= 1'b0;
					if (xin & (fcnt != 4'd0)) pend_n[I_CC] = 1'b1;
					else ints_n[I_CC] = 1'b1;
				end else if (s_req) begin
					if (s_phase != pctl[2:0]) begin
						xfer <= 1'b0;
						if (xin & ffull) pend_n[I_SR] = 1'b1;
						else ints_n[I_SR] = 1'b1;
					end else if (xin) begin
						if (!ffull) begin
							push = 1'b1;
							tc <= tc - 24'd1;
							ack <= 1'b1;
							if (s_phase == PH_MSGIN && tc == 24'd1) ackhold <= 1'b1;
						end
					end else begin
						if (!fempty) begin
							odat <= fifo[rp];
							pop = 1'b1;
							if (s_phase == PH_MSGOUT && tc == 24'd1) atn <= 1'b0;
							tc <= tc - 24'd1;
							ack <= 1'b1;
						end
					end
				end
			end else if (!s_req) begin
				if (!ackhold) ack <= 1'b0;
				else if (tc == 24'd0) begin	// last Message In byte: ACK stays out
					xfer <= 1'b0;
					if (fcnt != 4'd0) pend_n[I_CC] = 1'b1;
					else ints_n[I_CC] = 1'b1;
				end
			end
		end

		// --- CPU: DREG read pops, DREG write pushes
		if (rd_end && a_l == R_DREG && !fempty) pop = 1'b1;

		// --- CPU: register writes
		if (wr_end) begin
			case (a_l)
			R_BDID: bdid <= d_l[2:0];
			R_SCTL: begin
				sctl <= d_l;
				if (d_l[7]) begin			// RD: reset the SPC (BDID and SCTL stay)
					scmd <= 8'h00;
					ints_n = 8'h00;
					pend_n = 8'h00;
					pctl <= 8'h00;
					temp <= 8'h00;
					tc <= 24'd0;
					connected <= 1'b0;
					selwait <= 1'b0;
					ack <= 1'b0;
					ackhold <= 1'b0;
					atn <= 1'b0;
					xfer <= 1'b0;
					fclr = 1'b1;
				end else if (d_l[6]) begin	// CR: reset the transfer control
					xfer <= 1'b0;
					pend_n = 8'h00;
					fclr = 1'b1;
				end
			end
			R_SCMD: begin
				scmd <= d_l;
				if (!sctl[7]) begin
					if (d_l[4]) begin
						if (!scmd[4]) begin		// RST: the bus and the SPC's part in it reset
							connected <= 1'b0;
							selwait <= 1'b0;
							ack <= 1'b0;
							ackhold <= 1'b0;
							atn <= 1'b0;
							xfer <= 1'b0;
							pend_n = 8'h00;
							fclr = 1'b1;
							ints_n[I_RC] = 1'b1;
						end
					end else case (d_l[7:5])
					3'd0: selwait <= 1'b0;				// Bus Release: give up a waiting Select
					3'd1: if (!connected & !selwait) begin	// Select
						selwait <= 1'b1;
						selinf <= (tc[23:8] == 16'd0);
					end
					3'd2: atn <= 1'b0;					// Reset ATN
					3'd3: atn <= 1'b1;					// Set ATN
					3'd4: if (connected) begin			// Transfer
						xin <= pctl[0];
						fclr = 1'b1;
						pend_n = 8'h00;
						if (tc == 24'd0) ints_n[I_CC] = 1'b1;
						else xfer <= 1'b1;
					end
					3'd6: begin						// Reset ACK
						ack <= 1'b0;
						ackhold <= 1'b0;
					end
					3'd7: if (!ack & !xfer) begin		// Set ACK
						if (s_io) tin <= s_din;
						ack <= 1'b1;
					end
					default: ;							// Transfer Pause: target only
					endcase
				end
			end
			R_INTS: begin
				ints_n = ints_n & ~d_l;
				// Time Out cleared during a Select: let SEL go, or wait the new time
				if (d_l[I_TO] & selwait) begin
					if (tc[23:8] == 16'd0) selwait <= 1'b0;
					else selinf <= 1'b0;
				end
			end
			R_PCTL: pctl <= d_l & 8'h87;
			R_DREG: if (xfer & ~xin & ~ffull) begin
				push = 1'b1;
				pushd = d_l;
			end
			R_TEMP: temp <= d_l;
			R_TCH:  tc[23:16] <= d_l;
			R_TCM:  tc[15:8] <= d_l;
			R_TCL:  tc[7:0] <= d_l;
			default: ;
			endcase
		end

		// --- FIFO (a reset of it wins over this clock's push and pop)
		if (fclr) begin
			wp <= 3'd0;
			rp <= 3'd0;
			fcnt <= 4'd0;
		end else begin
			if (push) begin
				fifo[wp] <= pushd;
				wp <= wp + 3'd1;
			end
			if (pop) rp <= rp + 3'd1;
			fcnt_n = fcnt + {3'd0, push} - {3'd0, pop};
			fcnt <= fcnt_n;
			// the end of an input transfer waits for the FIFO to empty
			if (fcnt_n == 4'd0 && pend_n != 8'h00 && !xfer) begin
				ints_n = ints_n | pend_n;
				pend_n = 8'h00;
			end
			// the target ended it early: only a full FIFO is waited for
			if (!fcnt_n[3] && pend_n[I_SR]) begin
				ints_n[I_SR] = 1'b1;
				pend_n[I_SR] = 1'b0;
			end
		end

		ints <= ints_n;
		pend <= pend_n;
	end
end

endmodule
