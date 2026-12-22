-- SPDX-License-Identifier: GPL-3.0-or-later
-- ascal with the generics sys_top.v gives it in the X68030 build and plain
-- vectors for ports. RAMSIZE is small, to keep the bench's frame buffer small.
LIBRARY ieee; USE ieee.std_logic_1164.ALL; USE ieee.numeric_std.ALL;
ENTITY NAME_wrap IS
	PORT (i_clk,i_ce,i_hs,i_vs,i_fl,i_de,o_clk,o_ce,avl_clk,reset_na,vrr,poly_wr : IN std_logic;
		i_rgb : IN std_logic_vector(23 DOWNTO 0);
		o_rgb : OUT std_logic_vector(23 DOWNTO 0);
		o_hs,o_vs,o_de,o_vbl,o_brd : OUT std_logic;
		o_lltune : OUT std_logic_vector(15 DOWNTO 0);
		mode : IN std_logic_vector(4 DOWNTO 0);
		htotal,hsstart,hsend,hdisp,hmin,hmax,vtotal,vsstart,vsend,vdisp,vmin,vmax,vrrmax : IN std_logic_vector(11 DOWNTO 0);
		poly_a : IN std_logic_vector(11 DOWNTO 0);
		poly_dw : IN std_logic_vector(9 DOWNTO 0);
		avl_waitrequest,avl_readdatavalid : IN std_logic;
		avl_readdata : IN std_logic_vector(127 DOWNTO 0);
		avl_burstcount : OUT std_logic_vector(7 DOWNTO 0);
		avl_writedata : OUT std_logic_vector(127 DOWNTO 0);
		avl_address : OUT std_logic_vector(27 DOWNTO 0);
		avl_write,avl_read : OUT std_logic;
		avl_byteenable : OUT std_logic_vector(15 DOWNTO 0));
END ENTITY;
ARCHITECTURE rtl OF NAME_wrap IS
	SUBTYPE u12 IS natural RANGE 0 TO 4095;
	FUNCTION n(v : std_logic_vector) RETURN u12 IS BEGIN RETURN to_integer(unsigned(v)); END FUNCTION;
	SIGNAL a,b,c,d,e,f,g,h,i,j,k,l,m : u12;
BEGIN
	a<=n(htotal); b<=n(hsstart); c<=n(hsend); d<=n(hdisp); e<=n(hmin); f<=n(hmax);
	g<=n(vtotal); h<=n(vsstart); i<=n(vsend); j<=n(vdisp); k<=n(vmin); l<=n(vmax); m<=n(vrrmax);
	u : ENTITY work.ascal
	GENERIC MAP (RAMBASE=>x"2000_0000",RAMSIZE=>x"0002_0000",PALETTE2=>false,FRAC=>8,N_DW=>128,N_AW=>28)
	PORT MAP (i_r=>unsigned(i_rgb(23 DOWNTO 16)),i_g=>unsigned(i_rgb(15 DOWNTO 8)),i_b=>unsigned(i_rgb(7 DOWNTO 0)),
		i_hs=>i_hs,i_vs=>i_vs,i_fl=>i_fl,i_de=>i_de,i_ce=>i_ce,i_clk=>i_clk,
		std_logic_vector(o_r)=>o_rgb(23 DOWNTO 16),std_logic_vector(o_g)=>o_rgb(15 DOWNTO 8),std_logic_vector(o_b)=>o_rgb(7 DOWNTO 0),
		o_hs=>o_hs,o_vs=>o_vs,o_de=>o_de,o_vbl=>o_vbl,o_brd=>o_brd,o_ce=>o_ce,o_clk=>o_clk,std_logic_vector(o_lltune)=>o_lltune,
		mode=>unsigned(mode),htotal=>a,hsstart=>b,hsend=>c,hdisp=>d,hmin=>e,hmax=>f,
		vtotal=>g,vsstart=>h,vsend=>i,vdisp=>j,vmin=>k,vmax=>l,vrr=>vrr,vrrmax=>m,
		poly_clk=>i_clk,poly_dw=>unsigned(poly_dw),poly_a=>unsigned(poly_a),poly_wr=>poly_wr,
		avl_clk=>avl_clk,avl_waitrequest=>avl_waitrequest,avl_readdata=>avl_readdata,avl_readdatavalid=>avl_readdatavalid,
		avl_burstcount=>avl_burstcount,avl_writedata=>avl_writedata,avl_address=>avl_address,avl_write=>avl_write,avl_read=>avl_read,
		avl_byteenable=>avl_byteenable,reset_na=>reset_na);
END ARCHITECTURE;
