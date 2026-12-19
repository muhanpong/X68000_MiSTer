-- SPDX-License-Identifier: GPL-3.0-or-later
-- cacheext with fillrange=1 (fill flags as a run of words) against the bit map
-- (fillrange=0), on cachecont's block-read pattern: clr, then words written in
-- address order from one start word, wrapping, a word per ram clock with
-- random ram_ce gaps; aborts hold clr while the rest of the burst still
-- writes (cachecont repeats brcache_clr each clock until the burst ends), and
-- the next burst may come without a clr of its own (cachecont's aborted path).
-- rd of both is compared at every edge of both clocks. With ORDER=0 (default)
-- they must be equal; ORDER=1 adds bursts that break the pattern (no clr
-- between two runs), where the run may only drop words: rd(run)='1' must have
-- rd(map)='1'.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
use std.textio.all;

entity tb_cacheext is
generic(
	SEED	:integer := 1;
	NCYC	:integer := 200000;
	AW		:integer := 7;
	ORDER	:integer := 0
);
end tb_cacheext;

architecture sim of tb_cacheext is
-- both clocks from time, so that their common rising edges are the same delta (a clock made
-- from the other one in a process would rise a delta later and see the ram side's new values)
signal	wclk	:std_logic := '1';	-- 80 MHz ram clock
signal	rclk	:std_logic := '0';	-- 40 MHz sys clock, rising with every other wclk rise
signal	done	:boolean := false;
signal	rstn	:std_logic := '0';
signal	ram_ce	:std_logic := '1';
signal	sys_ce	:std_logic := '1';
signal	wraddr	:std_logic_vector(AW-1 downto 0) := (others=>'0');
signal	wr		:std_logic := '0';
signal	clr		:std_logic := '0';
signal	rdaddr	:std_logic_vector(AW-1 downto 0) := (others=>'0');
signal	rd_map, rd_run	:std_logic;
shared variable n_cmp, n_one, n_wr, n_burst, n_abort, n_noclr, n_full, n_restart	:natural := 0;

procedure rnd(variable s1,s2:inout positive; n:integer; r:out integer) is
	variable u :real;
	variable t :integer;
begin
	uniform(s1,s2,u);
	t := integer(floor(u*real(n)));
	if t>=n then t:=n-1; end if;
	r := t;
end procedure;
begin
	wclk<=not wclk after 6.25 ns when not done else '0';
	rclk<=not rclk after 12.5 ns when not done else '0';

	um: entity work.cacheext generic map(AW,1,0) port map(wraddr,wr,clr,open,rdaddr,rd_map,'1',wclk,ram_ce,rclk,sys_ce,rstn);
	ur: entity work.cacheext generic map(AW,1,1) port map(wraddr,wr,clr,open,rdaddr,rd_run,'1',wclk,ram_ce,rclk,sys_ce,rstn);

	-- compare after every edge of the ram clock (the sys clock's edges are a subset)
	process
		variable l	:line;
	begin
		wait until falling_edge(wclk);
		if(rstn='1')then
			n_cmp:=n_cmp+1;
			if(rd_map='1')then n_one:=n_one+1; end if;
			if((ORDER=0 and rd_run/=rd_map) or (ORDER/=0 and rd_run='1' and rd_map='0'))then
				write(l, string'("MISMATCH at ")); write(l, now); write(l, string'(" rdaddr ")); write(l, to_integer(unsigned(rdaddr)));
				write(l, string'(" map ")); write(l, std_logic'image(rd_map)); write(l, string'(" run ")); write(l, std_logic'image(rd_run));
				writeline(output, l);
				report "cacheext fillrange differs from the bit map" severity failure;
			end if;
		end if;
	end process;

	-- reads: sys_ce one rclk in two or always, rdaddr held for a few sys clocks or changed every clock
	process(rclk)
		variable s1	:positive := SEED*31+7;
		variable s2	:positive := SEED*37+3;
		variable r	:integer;
	begin
		if rising_edge(rclk) then
			rnd(s1,s2,4,r);
			if(r=0)then sys_ce<='0'; else sys_ce<='1'; end if;
			rnd(s1,s2,3,r);
			if(r=0)then rnd(s1,s2,2**AW,r); rdaddr<=std_logic_vector(to_unsigned(r,AW)); end if;
		end if;
	end process;

	-- block reads in the ram clock domain
	process
		variable s1	:positive := SEED*7+3;
		variable s2	:positive := SEED*13+11;
		variable r,start,len,ab,k,cyc	:integer := 0;
		variable aborted	:boolean := false;
		variable l	:line;
		procedure tick is
			variable x	:integer;
		begin
			wait until rising_edge(wclk); wait for 1 ns;
			cyc:=cyc+1;
			rnd(s1,s2,8,x);
			if(x=0)then ram_ce<='0'; else ram_ce<='1'; end if;
		end procedure;
	begin
		for i in 0 to 3 loop tick; end loop;
		rstn<='1';
		while(cyc<NCYC)loop
			-- idle gap
			rnd(s1,s2,40,r);
			for i in 0 to r loop tick; end loop;
			-- start a block read: clr (one clock, as cachecont does on the IDLE->BREAD step), unless
			-- this is the aborted path, whose clr came with the abort
			if(aborted)then
				n_noclr:=n_noclr+1;
			else
				clr<='1';
				loop tick; exit when ram_ce='1'; end loop;
				clr<='0';
			end if;
			aborted:=false;
			if(ORDER/=0)then
				rnd(s1,s2,6,r);
				if(r=0)then
					-- out of pattern: a short run elsewhere, then the burst without a clr between
					rnd(s1,s2,2**AW,start); rnd(s1,s2,20,len);
					for i in 0 to len loop
						wraddr<=std_logic_vector(to_unsigned((start+i) mod 2**AW,AW)); wr<='1';
						loop tick; exit when ram_ce='1'; end loop;
					end loop;
					wr<='0'; n_restart:=n_restart+1;
				end if;
			end if;
			-- CAS latency and command gap before the first word
			rnd(s1,s2,8,r);
			for i in 0 to r loop tick; end loop;
			rnd(s1,s2,2**AW,start);
			-- burst length: the whole block (+ a word or two, as the controller may run on), or aborted
			rnd(s1,s2,4,r);
			if(r=0)then rnd(s1,s2,2**AW,ab); else ab:=-1; end if;
			rnd(s1,s2,3,len); len:=2**AW+len;
			n_burst:=n_burst+1;
			k:=0;
			while(k<len)loop
				wraddr<=std_logic_vector(to_unsigned((start+k) mod 2**AW,AW));
				wr<='1';
				if(k=ab)then aborted:=true; n_abort:=n_abort+1; end if;
				-- abort: clr every clock from here to the end of the burst
				if(aborted)then clr<='1'; end if;
				tick;
				if(ram_ce='1')then k:=k+1; n_wr:=n_wr+1; end if;
			end loop;
			if(not aborted)then n_full:=n_full+1; end if;
			wr<='0';
			clr<='0';
		end loop;
		done<=true;
		write(l, string'("PASS: seed ")); write(l, SEED); write(l, string'(" order ")); write(l, ORDER);
		write(l, string'(", ram clocks ")); write(l, cyc); write(l, string'(", compares ")); write(l, n_cmp);
		write(l, string'(" (flag set on ")); write(l, n_one); write(l, string'("), bursts ")); write(l, n_burst);
		write(l, string'(" (full ")); write(l, n_full); write(l, string'(", aborted ")); write(l, n_abort);
		write(l, string'(", without clr ")); write(l, n_noclr); write(l, string'(", out of pattern ")); write(l, n_restart);
		write(l, string'(")")); writeline(output, l);
		wait;
	end process;
end sim;
