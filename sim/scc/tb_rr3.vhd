-- SPDX-License-Identifier: GPL-3.0-or-later
-- rtl/SCC/scc.vhd with HAS_RR3 1 (the X68030MMU build), served the way
-- NetBSD's zs driver serves the mouse: vector 70 without status, channel B
-- receive interrupts, and on each interrupt RR3 of channel A read until it is
-- 0, with Reset IUS, RR1 and the data read for bit 2. MOUSECONV is replaced
-- by a source of three bytes for each request (channel B's RTS falling).
library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_unsigned.all;

entity MOUSECONV is
generic(CLKCYC :integer :=20000; SFTCYC :integer :=400);
port(
	REQ :in std_logic; DATOUT :out std_logic_vector(7 downto 0); RXED :out std_logic;
	MCLKIN :in std_logic; MCLKOUT :out std_logic; MDATIN :in std_logic; MDATOUT :out std_logic;
	clk :in std_logic; ce :in std_logic := '1'; rstn :in std_logic
);
end MOUSECONV;
architecture stub of MOUSECONV is
signal n :integer range 0 to 3 :=0;
signal t :integer range 0 to 400 :=0;
signal d :std_logic_vector(7 downto 0) :=x"A0";
begin
	MCLKOUT<='1'; MDATOUT<='1'; DATOUT<=d;
	process(clk)begin
		if rising_edge(clk) then
			if(rstn='0')then n<=0; t<=0; RXED<='0';
			elsif(ce='1')then
				RXED<='0';
				if(REQ='1')then n<=3; t<=400;
				elsif(n/=0)then
					if(t=0)then d<=d+1; RXED<='1'; n<=n-1; t<=400; else t<=t-1; end if;
				end if;
			end if;
		end if;
	end process;
end stub;

library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_unsigned.all;

entity tb_rr3 is
generic(HAS_RR3 :integer :=1);
end tb_rr3;
architecture sim of tb_rr3 is
signal clk,ce,rstn,rd,wr,doe,int,iack :std_logic :='0';
signal addr :std_logic_vector(23 downto 0) :=(others=>'0');
signal wdat,rdat,ivect :std_logic_vector(7 downto 0) :=(others=>'0');
signal fin :boolean :=false;
begin
	clk<=not clk after 12500 ps when not fin;
	process(clk) variable c :integer range 0 to 3 :=0; begin
		if rising_edge(clk) then if(c=3)then c:=0; ce<='1'; else c:=c+1; ce<='0'; end if; end if;
	end process;

	u :entity work.scc generic map(CLKCYC=>10000, HAS_RR3=>HAS_RR3) port map(
		addr=>addr, rd=>rd, wr=>wr, wdat=>wdat, rdat=>rdat, doe=>doe, int=>int, ivect=>ivect, iack=>iack,
		mclkin=>'1', mclkout=>open, mdatin=>'1', mdatout=>open, clk=>clk, ce=>ce, rstn=>rstn);

	process
		variable v,rr3 :std_logic_vector(7 downto 0);
		variable got,loops,ints :integer :=0;
		procedure cyc(n :integer) is begin
			for i in 1 to n loop wait until rising_edge(clk) and ce='1'; end loop;
		end procedure;
		procedure w(a :std_logic_vector(23 downto 0); d :std_logic_vector(7 downto 0)) is begin
			cyc(2); addr<=a; wdat<=d; wr<='1'; cyc(3); wr<='0'; cyc(1); addr<=x"000000"; cyc(1);
		end procedure;
		procedure r(a :std_logic_vector(23 downto 0)) is begin
			cyc(2); addr<=a; rd<='1'; cyc(3); v:=rdat; rd<='0'; cyc(1); addr<=x"000000"; cyc(1);
		end procedure;
		constant CB :std_logic_vector(23 downto 0) :=x"e98001"; constant DB :std_logic_vector(23 downto 0) :=x"e98003";
		constant CA :std_logic_vector(23 downto 0) :=x"e98005";
		procedure wreg(c :std_logic_vector(23 downto 0); n,d :std_logic_vector(7 downto 0)) is begin w(c,n); w(c,d); end procedure;
		procedure rreg(c :std_logic_vector(23 downto 0); n :std_logic_vector(7 downto 0)) is begin w(c,n); r(c); end procedure;
	begin
		cyc(8); rstn<='1'; cyc(8);
		wreg(CA,x"09",x"00"); wreg(CB,x"01",x"10"); wreg(CB,x"05",x"6a"); wreg(CA,x"02",x"70"); wreg(CA,x"09",x"08");
		rreg(CA,x"03"); assert v=x"00" report "RR3 not 0 with nothing received" severity failure;
		for k in 1 to 5 loop
			wreg(CB,x"05",x"68");              -- RTS falls: a report is asked for
			for b in 1 to 3 loop
				for i in 1 to 2000 loop exit when int='1'; cyc(1); end loop;
				assert int='1' report "no interrupt" severity failure;
				assert ivect=x"70" report "vector" severity failure;
				iack<='1'; cyc(2); iack<='0'; ints:=ints+1;
				loops:=0;
				loop
					rreg(CA,x"03"); rr3:=v;
					exit when rr3=x"00";
					assert rr3=x"04" report "RR3 has another bit" severity failure;
					w(CB,x"38"); rreg(CB,x"01"); assert v=x"00" report "RR1" severity failure;
					r(DB); got:=got+1;
					assert v=x"A0"+got report "data" severity failure;
					loops:=loops+1; assert loops<4 report "RR3 stays set" severity failure;
				end loop;
				assert got=ints report "interrupt without its byte" severity failure;
			end loop;
			wreg(CB,x"05",x"6a");
		end loop;
		wreg(CB,x"01",x"00");                  -- receive interrupts off: RR3 shows none
		wreg(CB,x"05",x"68"); cyc(1700);
		rreg(CA,x"03"); assert v=x"00" and int='0' report "RR3 or int with the interrupt off" severity failure;
		rreg(CB,x"00"); assert v(0)='1' report "RR0 Rx available" severity failure;
		report "PASS: " & integer'image(got) & " bytes in " & integer'image(ints) & " interrupts";
		fin<=true; wait;
	end process;
end sim;
