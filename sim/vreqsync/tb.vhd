-- SPDX-License-Identifier: GPL-3.0-or-later
-- vreqsync with requests that arrive bit by bit within two clocks, as the
-- timing constraints allow: at the first edge after a change every bit is the
-- old or the new one, at random. What comes out must be the requests that
-- were made, whole and in order, at most four clocks late.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;

entity tb is
generic(SEED : integer := 1; NCHG : integer := 20000);
end tb;

architecture sim of tb is
constant N : integer := 3;
constant W : integer := 16;
signal clk, rstn, stop : std_logic := '0';
signal d, q : std_logic_vector(N*W-1 downto 0) := (others=>'0');
begin
	clk <= not clk after 5 ns when stop='0' else '0';
	rstn <= '1' after 42 ns;
	dut : entity work.vreqsync generic map(N,W) port map(d,q,clk,'1',rstn);

	process
		variable s1, s2 : positive;
		variable r : real;
		type req_t is array(0 to N-1) of std_logic_vector(W-1 downto 0);
		variable old, new_v, got : req_t := (others=>(others=>'0'));
		variable hold, bad, seen : integer := 0;
		impure function rnd(x : integer) return integer is
		begin uniform(s1, s2, r); return integer(floor(r*real(x))); end function;
	begin
		s1 := SEED*7919+1; s2 := SEED*104729+3;
		wait until rstn='1';
		for c in 1 to NCHG loop
			wait until rising_edge(clk); wait for 1 ns;
			for i in 0 to N-1 loop
				if rnd(4)/=0 then new_v(i) := std_logic_vector(to_unsigned(rnd(65536), W)); end if;
				for b in 0 to W-1 loop
					if rnd(2)=0 then d(i*W+b) <= old(i)(b); else d(i*W+b) <= new_v(i)(b); end if;
				end loop;
			end loop;
			hold := 4+rnd(6);
			for k in 1 to hold loop
				wait until rising_edge(clk); wait for 1 ns;
				if k=1 then for i in 0 to N-1 loop d((i+1)*W-1 downto i*W) <= new_v(i); end loop; end if;
				for i in 0 to N-1 loop
					got(i) := q((i+1)*W-1 downto i*W);
					if got(i)/=old(i) and got(i)/=new_v(i) then bad := bad+1; end if;
					if k>=3 and got(i)/=new_v(i) then bad := bad+1; end if;
					seen := seen+1;
				end loop;
			end loop;
			old := new_v;
		end loop;
		if bad=0 then report "PASS: " & integer'image(seen) & " looks" severity note;
		else report "FAIL: " & integer'image(bad) & " wrong of " & integer'image(seen) severity note; end if;
		stop <= '1'; wait;
	end process;
end sim;
