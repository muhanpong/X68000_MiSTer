-- SPDX-License-Identifier: GPL-3.0-or-later
-- The sprite layer as X68K_top wires it: sprregs, sprram, spritec, and vidcont
-- for the line number. NAME becomes the build's name, REG its spr_y_reg. LATE
-- adds clocks to the line number, for the run that has to fail.
library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all;
entity NAME_wrap is port(
	clk, rstn :in std_logic;
	addr :in std_logic_vector(23 downto 0); wr :in std_logic; wdat :in std_logic_vector(15 downto 0);
	hres :in std_logic_vector(1 downto 0); vres, vd1, field, hfreq, hcomp, vpstart, vblank :in std_logic;
	hvbgn, hvend :in std_logic_vector(7 downto 0); vvbgn, vvend :in std_logic_vector(9 downto 0);
	line :out std_logic_vector(9 downto 0); dot :out std_logic_vector(7 downto 0));
end;
architecture rtl of NAME_wrap is
	constant LATE :integer := NLATE;
	type late_t is array(0 to 3) of std_logic_vector(9 downto 0);
	signal l :late_t;
	signal bwr :std_logic_vector(1 downto 0);
	signal spr_x, spr_y, xpos, ypos, b0x, b0y, b1x, b1y :std_logic_vector(9 downto 0);
	signal vr, hr, den, s_lh, bvr, bhr :std_logic;
	signal color, bcolor, d :std_logic_vector(3 downto 0);
	signal pat, bpat, s_vdisp :std_logic_vector(7 downto 0);
	signal pri, t1, t0, bgon, bgen, s_vres, s_hres :std_logic_vector(1 downto 0);
	signal s_hdisp :std_logic_vector(5 downto 0);
	signal sprno :std_logic_vector(6 downto 0);
	signal bga :std_logic_vector(12 downto 0);
	signal patno :std_logic_vector(9 downto 0);
	signal dx, dy :std_logic_vector(2 downto 0);
begin
	bwr <= wr & wr;
	bgen(0) <= bgon(0);
	bgen(1) <= bgon(1) when s_hres="00" else '0';
	l(0) <= spr_y;
	process(clk) begin if rising_edge(clk) then l(1 to 3) <= l(0 to 2); end if; end process;
	line <= spr_y;
	regs :entity work.sprregs port map(addr=>addr, b_rd=>'0', b_wr=>bwr, wrdat=>wdat, rddat=>open, datoe=>open,
		sprno=>sprno, xpos=>xpos, ypos=>ypos, VR=>vr, HR=>hr, COLOR=>color, PATNO=>pat, PRI=>pri,
		BG0Xpos=>b0x, BG0Ypos=>b0y, BG1Xpos=>b1x, BG1Ypos=>b1y, DISPEN=>den, BG1TXSEL=>t1, BG0TXSEL=>t0,
		BGON=>bgon, HTOTAL=>open, HDISP=>s_hdisp, VDISP=>s_vdisp, LH=>s_lh, VRES=>s_vres, HRES=>s_hres,
		sclk=>clk, sys_ce=>'1', vclk=>clk, vid_ce=>'1', hcomp=>hcomp, rstn=>rstn);
	mem :entity work.sprram port map(addr=>addr, b_rd=>'0', b_wr=>bwr, wrdat=>wdat, rddat=>open, datoe=>open,
		patno=>patno, dotx=>dx, doty=>dy, dot=>d, bg_addr=>bga, bg_VR=>bvr, bg_HR=>bhr, bg_COLOR=>bcolor, bg_PAT=>bpat,
		sclk=>clk, sys_ce=>'1', vclk=>clk, vid_ce=>'1', rstn=>rstn);
	spr :entity work.spritec port map(hres=>s_hres(0), bgen=>bgen, bg0asel=>t0(0), bg1asel=>t1(0), spren=>den,
		lh=>s_lh, vres=>s_vres, hfreq=>hfreq, hcomp=>hcomp, linenum=>l(LATE)(8 downto 0),
		bg0hoff=>b0x, bg0voff=>b0y, bg1hoff=>b1x, bg1voff=>b1y,
		sprno=>sprno, sprxpos=>xpos, sprypos=>ypos, sprVR=>vr, sprHR=>hr, sprCOLOR=>color, sprPAT=>pat, sprPRI=>pri,
		bgaddr=>bga, bgVR=>bvr, bgHR=>bhr, bgCOLOR=>bcolor, bgPAT=>bpat, patno=>patno, dotx=>dx, doty=>dy, dotin=>d,
		rdaddr=>spr_x(8 downto 0), dotout=>dot, clk=>clk, ce=>'1', rstn=>rstn);
	vc :entity work.vidcont generic map(arange=>22, ref_compositor=>false, spr_y_reg=>REG) port map(
		t_base	=>(others=>'0'),
		g_base	=>(others=>'0'),
		g00_addr	=>open,
		g00_rd	=>open,
		g00_rdat	=>(others=>'0'),
		g01_addr	=>open,
		g01_rd	=>open,
		g01_rdat	=>(others=>'0'),
		g02_addr	=>open,
		g02_rd	=>open,
		g02_rdat	=>(others=>'0'),
		g03_addr	=>open,
		g03_rd	=>open,
		g03_rdat	=>(others=>'0'),
		g10_addr	=>open,
		g10_rd	=>open,
		g10_rdat	=>(others=>'0'),
		g11_addr	=>open,
		g11_rd	=>open,
		g11_rdat	=>(others=>'0'),
		g12_addr	=>open,
		g12_rd	=>open,
		g12_rdat	=>(others=>'0'),
		g13_addr	=>open,
		g13_rd	=>open,
		g13_rdat	=>(others=>'0'),
		t0_addr	=>open,
		t0_rd	=>open,
		t0_rdat0	=>(others=>'0'),
		t0_rdat1	=>(others=>'0'),
		t0_rdat2	=>(others=>'0'),
		t0_rdat3	=>(others=>'0'),
		t1_addr	=>open,
		t1_rd	=>open,
		t1_rdat0	=>(others=>'0'),
		t1_rdat1	=>(others=>'0'),
		t1_rdat2	=>(others=>'0'),
		t1_rdat3	=>(others=>'0'),
		g0_caddr	=>open,
		g0_clear	=>open,
		g1_caddr	=>open,
		g1_clear	=>open,
		g2_caddr	=>open,
		g2_clear	=>open,
		g3_caddr	=>open,
		g3_clear	=>open,
		t_hoffset	=>(others=>'0'),
		t_voffset	=>(others=>'0'),
		g0_hoffset	=>(others=>'0'),
		g0_voffset	=>(others=>'0'),
		g1_hoffset	=>(others=>'0'),
		g1_voffset	=>(others=>'0'),
		g2_hoffset	=>(others=>'0'),
		g2_voffset	=>(others=>'0'),
		g3_hoffset	=>(others=>'0'),
		g3_voffset	=>(others=>'0'),
		gmode	=>(others=>'0'),
		memres	=>'0',
		hres	=>hres,
		vres	=>vres,
		vd1	=>vd1,
		field	=>field,
		sp_vres	=>s_vres(0),
		sp_lh	=>s_lh,
		txten	=>'0',
		grpen	=>'0',
		spren	=>'0',
		graphen	=>(others=>'0'),
		grpri	=>(others=>'0'),
		pri_sp	=>(others=>'0'),
		pri_tx	=>(others=>'0'),
		pri_gr	=>(others=>'0'),
		exon	=>'0',
		hp	=>'0',
		bp	=>'0',
		gg	=>'0',
		gt	=>'0',
		ah	=>'0',
		ys	=>'0',
		vht	=>'0',
		lsel	=>'0',
		lbaddr	=>open,
		lbwdat	=>open,
		lbwr	=>open,
		hcomp	=>hcomp,
		vpstart	=>vpstart,
		hrl	=>'0',
		hfreq	=>hfreq,
		htotal	=>(others=>'0'),
		hvbgn	=>hvbgn,
		hvend	=>hvend,
		vtotal	=>(others=>'0'),
		vvbgn	=>vvbgn,
		vvend	=>vvend,
		sp_hdisp	=>s_hdisp,
		sp_vdisp	=>s_vdisp,
		addrx	=>spr_x,
		addry	=>spr_y,
		sprite_in	=>(others=>'0'),
		tpalno	=>open,
		tpalin	=>(others=>'0'),
		tpal0in	=>(others=>'0'),
		gpal0in	=>(others=>'0'),
		spalno	=>open,
		spalin	=>(others=>'0'),
		gpal0no	=>open,
		gpal1no	=>open,
		gpalin	=>(others=>'0'),
		gpal0no2	=>open,
		gpal1no2	=>open,
		gpalin2	=>(others=>'0'),
		gpalevenin	=>(others=>'0'),
		gpalodd2in	=>(others=>'0'),
		vvideoen	=>open,
		rintline	=>(others=>'0'),
		r09_wr_toggle	=>'0',
		rint	=>open,
		vlineno	=>open,
		gclrbgn	=>'0',
		gclrend	=>'0',
		gclrpage	=>(others=>'0'),
		gclrbusy	=>open,
		hblank	=>'0',
		vblank	=>vblank,
		is_24khz	=>'0',
		mix_fix	=>'0',
		vidclk	=>clk,
		vid_ce	=>'1',
		rstn	=>rstn);
end;
