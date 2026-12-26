-- SPDX-License-Identifier: GPL-3.0-or-later
-- The processor's port of memcont, with a master that gives the address and
-- the strobes at the same clock, as x68030_cpu does: masked writes (a pixel of
-- a 16-colour page), byte and word writes and reads, close together in a few
-- blocks and in more blocks than the controller keeps, with a screen that
-- reads lines meanwhile. Every read is compared with a model.
library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_arith.conv_std_logic_vector;
use ieee.std_logic_unsigned.all;
use ieee.math_real.all;

entity tb is
generic(SEED : integer := 1; NOPS : integer := 20000; RMWCHK : integer := 1);
end tb;

architecture sim of tb is
signal rclk, sclk, rstn, inidone, stop : std_logic := '0';
signal b_addr : std_logic_vector(23 downto 0) := (others=>'0');
signal b_wdat, b_rdat, b_msk : std_logic_vector(15 downto 0) := (others=>'0');
signal b_rd, b_ack : std_logic := '0';
signal b_wr, b_rmw : std_logic_vector(1 downto 0) := "00";
signal g_addr : std_logic_vector(23 downto 0) := x"001000";
signal g_rd : std_logic := '0';
signal cke, cs_n, ras_n, cas_n, we_n, udq, ldq, ba1, ba0 : std_logic;
signal a : std_logic_vector(12 downto 0);
signal dq : std_logic_vector(15 downto 0);
signal z24 : std_logic_vector(23 downto 0) := (others=>'0');
signal z22 : std_logic_vector(21 downto 0) := (others=>'0');
signal z16 : std_logic_vector(23 downto 8) := (others=>'0');
begin
	process begin		-- 80 MHz and 40 MHz, edges together
		while stop='0' loop
			rclk <= '1'; sclk <= '1'; wait for 6.25 ns; rclk <= '0'; wait for 6.25 ns;
			rclk <= '1'; sclk <= '0'; wait for 6.25 ns; rclk <= '0'; wait for 6.25 ns;
		end loop;
		wait;
	end process;
	rstn <= '1' after 200 ns;

	dut : entity work.memcont generic map(AWIDTH=>24, CAWIDTH=>9, BRSIZE=>8, BRBLOCKS=>8, CLKMHZ=>80, REFINT=>10, REFCNT=>64, BRFILL=>1, RMWCHK=>RMWCHK) port map(
		PMEMCKE=>cke, PMEMCS_N=>cs_n, PMEMRAS_N=>ras_n, PMEMCAS_N=>cas_n, PMEMWE_N=>we_n, PMEMUDQ=>udq, PMEMLDQ=>ldq,
		PMEMBA1=>ba1, PMEMBA0=>ba0, PMEMADR=>a, PMEMDAT=>dq,
		b_addr=>b_addr, b_wdat=>b_wdat, b_rdat=>b_rdat, b_rd=>b_rd, b_wr=>b_wr, b_rmw=>b_rmw, b_rmwmsk=>b_msk, b_ack=>b_ack, b_cpy=>'0',
		g00_addr=>g_addr, g00_rd=>g_rd, g01_addr=>g_addr, g01_rd=>g_rd, g02_addr=>g_addr, g02_rd=>g_rd, g03_addr=>g_addr, g03_rd=>g_rd,
		g10_addr=>z24, g10_rd=>'0', g11_addr=>z24, g11_rd=>'0', g12_addr=>z24, g12_rd=>'0', g13_addr=>z24, g13_rd=>'0',
		t0_addr=>z22, t0_rd=>'0', t1_addr=>z22, t1_rd=>'0',
		g0_caddr=>z16, g0_clear=>'0', g1_caddr=>z16, g1_clear=>'0', g2_caddr=>z16, g2_clear=>'0', g3_caddr=>z16, g3_clear=>'0',
		initdone=>inidone, sclk=>sclk, vclk=>rclk, fclk=>sclk, rclk=>rclk, rstn=>rstn);

	ram : entity work.sdram_model port map(clk=>rclk, cs_n=>cs_n, ras_n=>ras_n, cas_n=>cas_n, we_n=>we_n, udq=>udq, ldq=>ldq, ba(1)=>ba1, ba(0)=>ba0, a=>a, dq=>dq);

	process begin		-- the screen: another line every 31.7 us
		wait until inidone='1';
		g_rd <= '1';
		while stop='0' loop
			wait for 31.7 us; wait until rising_edge(rclk);
			g_addr(13 downto 9) <= g_addr(13 downto 9) + 1;
		end loop;
		wait;
	end process;

	process
		type mem_t is array(0 to 2**12-1) of std_logic_vector(15 downto 0);
		variable m : mem_t := (others=>x"0000");
		variable s1, s2 : positive;
		variable r : real;
		variable blk, w, k, bad, reads, n, waits : integer := 0;
		variable ad : integer;
		variable d, e, mask : std_logic_vector(15 downto 0);
		impure function rnd(x : integer) return integer is
		begin uniform(s1, s2, r); return integer(floor(r*real(x))); end function;
		procedure xfer is		-- strobes are up; until the acknowledge, then a gap
		begin
			waits := 0;
			loop
				wait until rising_edge(sclk); waits := waits+1;
				exit when b_ack='1' and waits>1;
				assert waits<4000 report "no acknowledge" severity failure;
			end loop;
			d := b_rdat;
			b_rd <= '0'; b_wr <= "00"; b_rmw <= "00";
			for i in 0 to 1+rnd(3) loop wait until rising_edge(sclk); end loop;
		end procedure;
	begin
		s1 := SEED*7919+1; s2 := SEED*104729+3;
		wait until inidone='1';
		for i in 1 to 20 loop wait until rising_edge(sclk); end loop;
		for i in 0 to 2**12-1 loop		-- known contents
			d := conv_std_logic_vector(rnd(65536), 16); m(i) := d;
			b_addr <= conv_std_logic_vector(i, 24); b_wdat <= d; b_wr <= "11"; xfer;
		end loop;
		for i in 1 to NOPS loop
			k := rnd(100);
			if k<4 then blk := rnd(16); w := rnd(256);			-- another block
			elsif k<10 then w := rnd(256);						-- elsewhere in the block
			elsif k<40 then w := (w+254) mod 256;				-- a longword back
			else w := (w+1) mod 256; end if;
			ad := blk*256+w; b_addr <= conv_std_logic_vector(ad, 24);
			k := rnd(100);
			if k<65 then
				mask := x"0000"; n := rnd(4); mask(n*4+3 downto n*4) := "1111";
				e := conv_std_logic_vector(rnd(65536), 16);
				b_wdat <= e; b_msk <= mask; b_rmw <= "11"; xfer;
				m(ad) := (m(ad) and not mask) or (e and mask);
			elsif k<80 then
				e := conv_std_logic_vector(rnd(65536), 16); n := rnd(3)+1;
				b_wdat <= e; b_wr <= conv_std_logic_vector(n, 2); xfer;
				if n mod 2=1 then m(ad)(7 downto 0) := e(7 downto 0); end if;
				if n/2=1 then m(ad)(15 downto 8) := e(15 downto 8); end if;
			else
				b_rd <= '1'; xfer; reads := reads+1;
				if d/=m(ad) then bad := bad+1; m(ad) := d; end if;
			end if;
		end loop;
		for i in 0 to 2**12-1 loop		-- all of it
			b_addr <= conv_std_logic_vector(i, 24); b_rd <= '1'; xfer; reads := reads+1;
			if d/=m(i) then bad := bad+1; end if;
		end loop;
		if bad=0 then report "PASS: " & integer'image(reads) & " reads" severity note;
		else report "FAIL: " & integer'image(bad) & " wrong of " & integer'image(reads) & " reads" severity note; end if;
		stop <= '1'; wait;
	end process;
end sim;
