-- SPDX-License-Identifier: GPL-3.0-or-later
-- cacheext when what the CPU side's clock says about itself arrives late at
-- the memory's side: a block is cleared and filled over and over; the word
-- asked for must not show before it is written, and must show soon after.
-- run_clk.sh puts the delays (dr, df: the sampled clock's edges, clktgl 0;
-- dt: the toggle, clktgl 1) into a copy of cacheext.vhd.
library ieee; use ieee.std_logic_1164.all; use ieee.std_logic_arith.all; use ieee.std_logic_unsigned.all; use std.textio.all;
entity tb_clk is generic(tgl:integer:=0; drps,dfps,dtps:integer:=0; phase:integer:=0); end tb_clk;
architecture sim of tb_clk is
signal wclk,rclk:std_logic:='0'; signal rstn,wr,clr:std_logic:='0'; signal rd,busy,full:std_logic;
signal wa,ra:std_logic_vector(7 downto 0):=(others=>'0'); signal written:boolean:=false; signal stop:boolean:=false;
begin
	process begin wait for 6250 ps; while not stop loop wclk<='1'; rclk<=not rclk; wait for 6250 ps; wclk<='0'; wait for 6250 ps; end loop; wait; end process;
	u:entity work.cacheext generic map(8,1,1,tgl,drps*1 ps,dfps*1 ps,dtps*1 ps) port map(wa,wr,clr,busy,ra,rd,'1',wclk,'1',rclk,'1',rstn,full);
	process
	variable l:line; variable stuck,early,slow,n:integer:=0;
	begin
		for i in 1 to 8 loop wait until rising_edge(wclk); end loop; rstn<='1';
		for k in 0 to 199 loop
			for i in 0 to 3+((k+phase) mod 4) loop wait until rising_edge(wclk); end loop;
			ra<=conv_std_logic_vector((k*37) mod 256,8); clr<='1'; written<=false;
			wait until rising_edge(wclk); clr<='0';
			for i in 0 to 5 loop wait until rising_edge(wclk); end loop;
			for i in 0 to 255 loop                                    -- from the word asked for, wrapping, as BREAD does
				wa<=conv_std_logic_vector((k*37+128+i) mod 256,8); wr<='1'; wait until rising_edge(wclk);
				if (i>0 and conv_integer(wa)=(k*37) mod 256) then written<=true; end if;
			end loop;
			wr<='0'; written<=true; n:=0;
			while rd/='1' and n<40 loop wait until rising_edge(rclk); n:=n+1; end loop;
			if n>=40 then stuck:=stuck+1; elsif n>slow then slow:=n; end if;
		end loop;
		write(l,string'("tgl ")); write(l,tgl); write(l,string'(" delays ps ")); write(l,drps); write(l,string'("/")); write(l,dfps); write(l,string'("/")); write(l,dtps);
		write(l,string'(": blocks that never had a word ")); write(l,stuck); write(l,string'(" of 200")); writeline(output,l);
		stop<=true; wait;
	end process;
	-- 25 ns after the CPU's clock is when its registers look; the first look after the clear may still see the old block (cachecont holds the answer back by clr)
	process(rclk) variable since:integer:=9; begin
		if rising_edge(rclk) then
			if clr='1' then since:=0; elsif since<9 then since:=since+1; end if;
			assert not(rd='1' and not written and since<9 and since>0 and rstn='1' and clr='0' and now>2 us) report "EARLY word shown before it is written" severity warning;
		end if;
	end process;
end sim;
