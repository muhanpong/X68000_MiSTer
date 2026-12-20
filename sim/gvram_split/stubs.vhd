-- Stand-ins for the block RAM wrappers, for sim/gvram_split only.
-- gvram_bram checks, at every port-B clock, that each plane's own port-B
-- address (p_address_b, BSPLIT) equals the shared one (c0/c1_address_b).
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity gvram_bram is
generic(BSPLIT : integer := 0);
port(
	c0_address_a : in std_logic_vector(15 downto 0); c0_data_a : in std_logic_vector(15 downto 0);
	c0_wren_a : in std_logic := '0'; c0_nibbleena_a : in std_logic_vector(3 downto 0) := "1111";
	c0_q_a : out std_logic_vector(15 downto 0);
	c0_address_b : in std_logic_vector(15 downto 0); c0_q_b : out std_logic_vector(15 downto 0);
	c1_address_a : in std_logic_vector(15 downto 0); c1_data_a : in std_logic_vector(15 downto 0);
	c1_wren_a : in std_logic := '0'; c1_nibbleena_a : in std_logic_vector(3 downto 0) := "1111";
	c1_q_a : out std_logic_vector(15 downto 0);
	c1_address_b : in std_logic_vector(15 downto 0); c1_q_b : out std_logic_vector(15 downto 0);
	clock_a : in std_logic; clock_b : in std_logic;
	p_address_b : in std_logic_vector(127 downto 0) := (others=>'0')
);
end gvram_bram;

architecture sim of gvram_bram is
begin
	c0_q_a <= c0_address_a; c1_q_a <= c1_address_a;
	c0_q_b <= c0_address_b; c1_q_b <= c1_address_b;
	process
		variable checks, changes, fails : natural := 0;
		variable last : std_logic_vector(15 downto 0) := (others=>'0');
	begin
		while now < 4 ms loop
			wait until rising_edge(clock_b);
			for i in 0 to 3 loop
				if p_address_b(i*16+15 downto i*16) /= c0_address_b or
				   p_address_b((4+i)*16+15 downto (4+i)*16) /= c1_address_b then
					fails := fails + 1;
					if fails <= 5 then report "plane address differs at plane " & integer'image(i) severity error; end if;
				end if;
			end loop;
			checks := checks + 1;
			if c0_address_b /= last then changes := changes + 1; end if;
			last := c0_address_b;
		end loop;
		report "checks=" & integer'image(checks) & " address changes=" & integer'image(changes) &
		       " fails=" & integer'image(fails);
		if fails = 0 and changes > 10000 then report "PASS"; else report "FAIL" severity failure; end if;
		wait;
	end process;
end sim;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
entity CACHEMEMWN is
generic(awidth : integer := 8; ramtype : string := "AUTO");
port(data : in std_logic_vector(15 downto 0); rdaddress : in std_logic_vector(awidth-1 downto 0); rdclock : in std_logic;
	wraddress : in std_logic_vector(awidth-1 downto 0); wrclock : in std_logic := '1'; wren : in std_logic := '0';
	q : out std_logic_vector(15 downto 0));
end CACHEMEMWN;
architecture sim of CACHEMEMWN is
	type mem_t is array(0 to 2**awidth-1) of std_logic_vector(15 downto 0);
	signal mem : mem_t := (others=>(others=>'0'));
begin
	process(wrclock) begin
		if rising_edge(wrclock) then if wren='1' then mem(to_integer(unsigned(wraddress)))<=data; end if; end if;
	end process;
	process(rdclock) begin
		if rising_edge(rdclock) then q<=mem(to_integer(unsigned(rdaddress))); end if;
	end process;
end sim;
