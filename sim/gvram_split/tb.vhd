-- sim/gvram_split: gvram_ctrl with BSPLIT 1 under random graphic reads, CPU
-- writes and clears; the gvram_bram stand-in checks the per-plane addresses.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;

entity tb is end tb;
architecture sim of tb is
	constant AW : integer := 23;
	signal rclk, vclk, sclk : std_logic := '0';
	signal rstn : std_logic := '0';
	type a_t is array(0 to 7) of std_logic_vector(AW-1 downto 0);
	signal ga : a_t := (others=>(others=>'0'));
	signal grd : std_logic_vector(7 downto 0) := (others=>'0');
	type d_t is array(0 to 7) of std_logic_vector(15 downto 0);
	signal gd : d_t;
	signal gack : std_logic_vector(7 downto 0);
	signal cpu_addr : std_logic_vector(17 downto 0) := (others=>'0');
	signal cpu_wdat : std_logic_vector(15 downto 0) := (others=>'0');
	signal cpu_wr, cpu_rmw : std_logic_vector(1 downto 0) := "00";
	signal cpu_rd, cpu_ack : std_logic;
	signal cpu_rdat : std_logic_vector(15 downto 0);
	signal clr : std_logic_vector(3 downto 0) := (others=>'0');
	signal caddr : std_logic_vector(AW-1 downto 8) := (others=>'0');
begin
	rclk <= not rclk after 6.25 ns;
	sclk <= not sclk after 12.5 ns;
	vclk <= not vclk after 7 ns;

	dut: entity work.gvram_ctrl generic map(awidth=>AW, BSPLIT=>1) port map(
		g00_addr=>ga(0), g00_rd=>grd(0), g00_rdat=>gd(0), g00_ack=>gack(0),
		g01_addr=>ga(1), g01_rd=>grd(1), g01_rdat=>gd(1), g01_ack=>gack(1),
		g02_addr=>ga(2), g02_rd=>grd(2), g02_rdat=>gd(2), g02_ack=>gack(2),
		g03_addr=>ga(3), g03_rd=>grd(3), g03_rdat=>gd(3), g03_ack=>gack(3),
		g10_addr=>ga(4), g10_rd=>grd(4), g10_rdat=>gd(4), g10_ack=>gack(4),
		g11_addr=>ga(5), g11_rd=>grd(5), g11_rdat=>gd(5), g11_ack=>gack(5),
		g12_addr=>ga(6), g12_rd=>grd(6), g12_rdat=>gd(6), g12_ack=>gack(6),
		g13_addr=>ga(7), g13_rd=>grd(7), g13_rdat=>gd(7), g13_ack=>gack(7),
		g0_caddr=>caddr, g0_clear=>clr(0), g1_caddr=>caddr, g1_clear=>clr(1),
		g2_caddr=>caddr, g2_clear=>clr(2), g3_caddr=>caddr, g3_clear=>clr(3),
		cpu_addr=>cpu_addr, cpu_wdat=>cpu_wdat, cpu_rdat=>cpu_rdat, cpu_wr=>cpu_wr, cpu_rd=>'0',
		cpu_rmw=>cpu_rmw, cpu_rmwmask=>x"FFFF", cpu_ack=>cpu_ack, gmode=>"11",
		rclk=>rclk, vclk=>vclk, sclk=>sclk, rstn=>rstn);

	process
		variable s1, s2 : positive := 7;
		variable r : real;
	begin
		wait for 100 ns; rstn <= '1';
		loop
			wait until rising_edge(vclk);
			for i in 0 to 7 loop
				uniform(s1, s2, r);
				if r < 0.05 then   -- new random row now and then
					uniform(s1, s2, r);
					ga(i) <= std_logic_vector(to_unsigned(integer(r * 262143.0), AW));
				end if;
				uniform(s1, s2, r);
				if r < 0.5 then grd(i) <= '1'; else grd(i) <= '0'; end if;
			end loop;
		end loop;
	end process;

	process
		variable s1, s2 : positive := 11;
		variable r : real;
	begin
		wait for 200 ns;
		loop
			wait until rising_edge(sclk);
			uniform(s1, s2, r);
			if r < 0.02 then
				uniform(s1, s2, r);
				cpu_addr <= std_logic_vector(to_unsigned(integer(r * 262143.0), 18));
				cpu_wr <= "11";
			elsif cpu_ack = '1' then
				cpu_wr <= "00";
			end if;
			uniform(s1, s2, r);
			if r < 0.001 then clr <= "0001"; caddr <= std_logic_vector(to_unsigned(integer(r * 1000.0), AW-8));
			else clr <= "0000"; end if;
		end loop;
	end process;
end sim;
