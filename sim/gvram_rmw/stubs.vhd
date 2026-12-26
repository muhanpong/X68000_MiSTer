-- SPDX-License-Identifier: GPL-3.0-or-later
-- Stand-ins for the block RAM wrappers of rtl/cycV, for sim/gvram_rmw only.
library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_unsigned.all;

entity CACHEMEMN is
generic(awidth : integer := 8; dwidth : integer := 8);
port(
	address_a, address_b : in std_logic_vector(awidth-1 downto 0);
	clock_a : in std_logic := '1'; clock_b : in std_logic := '1';
	data_a, data_b : in std_logic_vector(dwidth-1 downto 0);
	wren_a : in std_logic := '0'; wren_b : in std_logic := '0';
	q_a, q_b : out std_logic_vector(dwidth-1 downto 0)
);
end CACHEMEMN;

architecture sim of CACHEMEMN is
type mem_t is array(0 to 2**awidth-1) of std_logic_vector(dwidth-1 downto 0);
shared variable mem : mem_t := (others=>(others=>'0'));
begin
	process(clock_a) begin
		if rising_edge(clock_a) and not is_x(address_a) then
			if wren_a='1' then mem(conv_integer(address_a)) := data_a; end if;
			q_a <= mem(conv_integer(address_a));
		end if;
	end process;
	process(clock_b) begin
		if rising_edge(clock_b) and not is_x(address_b) then
			if wren_b='1' then mem(conv_integer(address_b)) := data_b; end if;
			q_b <= mem(conv_integer(address_b));
		end if;
	end process;
end sim;

library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_unsigned.all;

entity CACHEMEMWN is
generic(awidth : integer := 8; ramtype : string := "AUTO");
port(
	data : in std_logic_vector(15 downto 0);
	rdaddress : in std_logic_vector(awidth-1 downto 0); rdclock : in std_logic;
	wraddress : in std_logic_vector(awidth-1 downto 0); wrclock : in std_logic := '1';
	wren : in std_logic := '0';
	q : out std_logic_vector(15 downto 0)
);
end CACHEMEMWN;

architecture sim of CACHEMEMWN is
type mem_t is array(0 to 2**awidth-1) of std_logic_vector(15 downto 0);
shared variable mem : mem_t := (others=>(others=>'0'));
begin
	process(wrclock) begin
		if rising_edge(wrclock) and wren='1' then mem(conv_integer(wraddress)) := data; end if;
	end process;
	process(rdclock) begin
		if rising_edge(rdclock) and not is_x(rdaddress) then q <= mem(conv_integer(rdaddress)); end if;
	end process;
end sim;

-- SDR SDRAM: CL 2, full-page bursts, DQM; the low rows of each bank
library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_unsigned.all;

entity sdram_model is
port(
	clk : in std_logic; cs_n, ras_n, cas_n, we_n, udq, ldq : in std_logic;
	ba : in std_logic_vector(1 downto 0); a : in std_logic_vector(12 downto 0);
	dq : inout std_logic_vector(15 downto 0)
);
end sdram_model;

architecture sim of sdram_model is
type mem_t is array(0 to 2**18-1) of std_logic_vector(15 downto 0);
type row_t is array(0 to 3) of integer;
begin
	process(clk)
	variable mem : mem_t := (others=>x"0000");
	variable row : row_t := (others=>0);
	variable rd_next, rd_on, wr_on : boolean := false;
	variable rcol, wcol, rba, wba : integer := 0;
	variable cmd : std_logic_vector(2 downto 0);
	variable drive : integer := 0;
	impure function ix(b, c : integer) return integer is
	begin return (b*128 + row(b) mod 128)*512 + c mod 512; end function;
	procedure put(b, c : integer) is
	begin
		if ldq='0' then mem(ix(b,c))(7 downto 0) := dq(7 downto 0); end if;
		if udq='0' then mem(ix(b,c))(15 downto 8) := dq(15 downto 8); end if;
	end procedure;
	begin
		if rising_edge(clk) then
			cmd := ras_n & cas_n & we_n;
			if rd_next or rd_on then
				dq <= mem(ix(rba,rcol)) after 1 ns; rcol := rcol+1; rd_on := true;
			else
				dq <= (others=>'Z') after 1 ns;
			end if;
			rd_next := false;
			if wr_on and not (cs_n='0' and cmd/="111") then put(wba,wcol); wcol := wcol+1; end if;
			if cs_n='0' then
				case cmd is
				when "011" => row(conv_integer(ba)) := conv_integer(a);
				when "101" => rd_next := true; rcol := conv_integer(a(8 downto 0)); rba := conv_integer(ba); wr_on := false;
				when "100" => wba := conv_integer(ba); wcol := conv_integer(a(8 downto 0)); put(wba,wcol); wcol := wcol+1; wr_on := true; rd_on := false;
				when "110" | "010" | "001" => wr_on := false; rd_on := false;
				when others => null;
				end case;
			end if;
		end if;
	end process;
end sim;
