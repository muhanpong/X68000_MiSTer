//--------------------------------------------------------------------------//
// x68030_int1.v - interrupt level 1 with the X68030's SPC                  //
//                                                                          //
// On the X68030 two devices interrupt at level 1: the IOC (FDC, FDD, HDD,  //
// printer; vectors $60-$63 as the IOCS sets them up) and the built-in      //
// SCSI SPC, which answers the acknowledge first with its own vector $6C    //
// (pix68k, src/x68k/machine.cpp).                                          //
//                                                                          //
// INTcont takes level 1 on a rising edge (e_ln1 = '1'): one edge, one      //
// acknowledge.  A plain OR of the two requests would lose one of them when //
// both are up: the second rising edge never comes.  So each request is     //
// latched on its own rising edge and cleared by its own acknowledge        //
// (INTcont's ivack1 says which vector went out), and after each            //
// acknowledge the line drops for GAP ce clocks, so that a request still    //
// latched makes a new edge.  The vector is $6C while the SPC's request is  //
// latched, else the IOC's.  The IOC sees only its own acknowledges.        //
//                                                                          //
// Like INTcont, this runs on ce.                                           //
//--------------------------------------------------------------------------//

module x68030_int1 #(
	parameter [7:0] SPCVECT = 8'h6c,
	parameter       GAP     = 3
)(
	input            clk,
	input            ce,
	input            rstn,

	input            ioc_int,
	input      [7:0] ioc_vect,
	input            spc_irq,

	output           int1,		// to INTcont int1
	output     [7:0] vect1,		// to INTcont vect1
	input            iack1,		// INTcont iack1
	input      [7:0] ivack1,	// INTcont ivack1: the vector acknowledged
	output           ioc_iack	// to the IOC's iack
);

reg ioc_d, spc_d;
reg ioc_lat, spc_lat;
reg [1:0] gap;

wire spcack = iack1 & (ivack1 == SPCVECT);
wire iocack = iack1 & (ivack1 != SPCVECT);

always @(posedge clk or negedge rstn) begin
	if (!rstn) begin
		ioc_d <= 1'b0;
		spc_d <= 1'b0;
		ioc_lat <= 1'b0;
		spc_lat <= 1'b0;
		gap <= 2'd0;
	end else if (ce) begin
		ioc_d <= ioc_int;
		spc_d <= spc_irq;
		if (ioc_int & ~ioc_d) ioc_lat <= 1'b1;
		else if (iocack) ioc_lat <= 1'b0;
		if (spc_irq & ~spc_d) spc_lat <= 1'b1;
		else if (spcack) spc_lat <= 1'b0;
		if (iack1) gap <= GAP[1:0];
		else if (gap != 2'd0) gap <= gap - 2'd1;
	end
end

assign int1     = (ioc_lat | spc_lat) & (gap == 2'd0);
assign vect1    = spc_lat ? SPCVECT : ioc_vect;
assign ioc_iack = iocack;

endmodule
