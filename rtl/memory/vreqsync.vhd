-- SPDX-License-Identifier: GPL-3.0-or-later
-- The screen's requests for graphic lines, on their way from vidcont to the
-- memory controllers' state machines (cachecont, gvram_ctrl).
--
-- They change at a line boundary, or with the video mode from the 40 MHz side,
-- and need up to two rclk to arrive (X68000.sdc allows that). The state
-- machines look at them at every rclk and are one-hot: when some of their bits
-- see the new request and others still the old one, no state is left and the
-- controller stops for good, or two are. So a request goes on only when it was
-- the same at two edges, as cachecont does with the processor's (sb_*): it is
-- two to three rclk late, and all its bits change together.
library ieee;
use ieee.std_logic_1164.all;

entity vreqsync is
generic(
	n	:integer	:=8;	-- requests
	w	:integer	:=16	-- bits of one: its enable and its address
);
port(
	d		:in std_logic_vector(n*w-1 downto 0);
	q		:out std_logic_vector(n*w-1 downto 0);
	clk	:in std_logic;
	ce		:in std_logic := '1';
	rstn	:in std_logic
);
end vreqsync;

architecture rtl of vreqsync is
signal	first	:std_logic_vector(n*w-1 downto 0);
signal	good	:std_logic_vector(n*w-1 downto 0);
begin
	process(clk)begin
		if rising_edge(clk) then
			if(rstn='0')then
				first<=(others=>'0');
				good<=(others=>'0');
			elsif(ce='1')then
				first<=d;
				for i in 0 to n-1 loop
					if(first((i+1)*w-1 downto i*w)=d((i+1)*w-1 downto i*w))then
						good((i+1)*w-1 downto i*w)<=first((i+1)*w-1 downto i*w);
					end if;
				end loop;
			end if;
		end if;
	end process;
	q<=good;
end rtl;
