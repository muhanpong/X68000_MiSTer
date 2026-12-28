LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;
USE	IEEE.STD_LOGIC_UNSIGNED.ALL;

entity cacheext is
generic(
	awidth	:integer	:=8;
	cdcfilt	:integer	:=1;
	-- 1: keep the flags as one run of words (start, count) in place of a bit per
	-- word. Only for a block read that writes its words in address order from
	-- one start word, wrapping (cachecont's BREAD): then the run is the set of
	-- words written since clr. A write that does not continue the run starts a
	-- new run; with cdcfilt/=0 only.
	fillrange	:integer	:=0;
	-- 1: mask counts rclk's edges by a register that rclk toggles. 0: it samples
	-- rclk itself with wclk. That sample is right only when the clock, carried
	-- as data, arrives well between two edges of wclk; X68000.sdc does not check
	-- it, and it is different for each block and each placement. When it arrives
	-- at an edge, the rising and the falling one on its two sides, every sample
	-- is the same: no edge is seen, mask stays '0' and the block never has a word.
	clktgl	:integer	:=0
);
port(
	wraddr	:in std_logic_vector(awidth-1 downto 0);
	wr		:in std_logic;
	clr		:in std_logic;
	busy	:out std_logic;

	rdaddr	:in std_logic_vector(awidth-1 downto 0);
	rd		:out std_logic;
	masken	:in std_logic;

	wclk	:in std_logic;
	ram_ce  :in std_logic := '1';
	rclk	:in std_logic;
	sys_ce  :in std_logic := '1';
	rstn	:in std_logic;

	full	:out std_logic		-- fillrange: every word is written (0 without it)
);
end cacheext;

architecture rtl of cacheext is
constant len	:integer 	:=2**awidth;
signal	wrote	:std_logic_vector(len-1 downto 0);
signal	rdaddr_l	:std_logic_vector(awidth-1 downto 0);
signal	rdb1	:std_logic;
signal	mask	:std_logic;
signal	mcount	:integer range 0 to 3;
signal	srclk	:std_logic;
signal	lrclk	:std_logic;
signal	rdb	:std_logic;
signal	fr_start	:std_logic_vector(awidth-1 downto 0);
signal	fr_cnt	:std_logic_vector(awidth downto 0);
signal	fr_rd	:std_logic;
signal	stgl	:std_logic	:='0';
signal	stgl_q	:std_logic	:='0';
signal	stgl_l	:std_logic	:='0';
signal	redge	:std_logic;
begin
	assert fillrange=0 or cdcfilt/=0 report "cacheext: fillrange needs cdcfilt" severity failure;

	process(wclk,rstn)
	variable iwaddr	:integer range 0 to len-1;
	begin
		if rising_edge(wclk) then
			if(rstn='0')then
				wrote<=(others=>'0');
			elsif(ram_ce = '1')then
				if(clr='1')then
					wrote<=(others=>'0');
				elsif(wr='1')then
					iwaddr:=conv_integer(wraddr);
					wrote(iwaddr)<='1';
				end if;
			end if;
		end if;
	end process;

	process(rclk)begin
		if rising_edge(rclk) then
			if(sys_ce='1')then
				stgl<=not stgl;
			end if;
		end if;
	end process;
	process(wclk)begin
		if rising_edge(wclk) then
			if(ram_ce='1')then
				stgl_q<=stgl;
				stgl_l<=stgl_q;
			end if;
		end if;
	end process;
	redge<=	(stgl_q xor stgl_l) when clktgl/=0 else
			(srclk and not lrclk);

	process(wclk,rstn)begin
		if rising_edge(wclk) then
			if(rstn='0')then
				mask<='1';
				mcount<=0;
				srclk<='1';
				lrclk<='1';
			elsif(ram_ce = '1')then
				srclk<=rclk;
				lrclk<=srclk;
				if(clr='1')then
					mask<='0';
					mcount<=2;
				elsif(redge='1')then
					if(mcount>0)then
						mcount<=mcount-1;
					else
						mask<='1';
					end if;
				end if;
			end if;
		end if;
	end process;

	gen_cdc: if cdcfilt/=0 and fillrange=0 generate
		process(rclk,rstn)
		variable iraddr	:integer range 0 to len-1;
		begin
			if rising_edge(rclk) then
				if(rstn='0')then
					rdaddr_l<=(others=>'0');
					rdb1<='0';
					rdb<='0';
				elsif(sys_ce = '1')then
					iraddr:=conv_integer(rdaddr);
					rdaddr_l<=rdaddr;
					rdb1<=wrote(iraddr);
					if(rdaddr_l=rdaddr)then
						rdb<=rdb1 and wrote(iraddr);
					else
						rdb<='0';
					end if;
				end if;
			end if;
		end process;
	end generate;

	gen_range: if cdcfilt/=0 and fillrange/=0 generate
		process(wclk)begin
			if rising_edge(wclk) then
				if(rstn='0')then
					fr_start<=(others=>'0');
					fr_cnt<=(others=>'0');
				elsif(ram_ce = '1')then
					if(clr='1')then
						fr_cnt<=(others=>'0');
					elsif(wr='1' and fr_cnt(awidth)='0')then
						if(fr_cnt=0 or wraddr/=fr_start+fr_cnt(awidth-1 downto 0))then
							-- synthesis translate_off
							assert fr_cnt=0 report "cacheext: fill out of order, run restarted" severity warning;
							-- synthesis translate_on
							fr_start<=wraddr;
							fr_cnt<=(0=>'1',others=>'0');
						else
							fr_cnt<=fr_cnt+1;
						end if;
					end if;
				end if;
			end if;
		end process;

		-- word rdaddr is in the run: (rdaddr-start) mod len < count
		fr_rd<=	'1' when fr_cnt(awidth)='1' else
				'1' when ('0' & (rdaddr-fr_start))<fr_cnt else
				'0';

		process(rclk,rstn)begin
			if rising_edge(rclk) then
				if(rstn='0')then
					rdaddr_l<=(others=>'0');
					rdb1<='0';
					rdb<='0';
				elsif(sys_ce = '1')then
					rdaddr_l<=rdaddr;
					rdb1<=fr_rd;
					if(rdaddr_l=rdaddr)then
						rdb<=rdb1 and fr_rd;
					else
						rdb<='0';
					end if;
				end if;
			end if;
		end process;
	end generate;

	gen_seq: if cdcfilt=0 generate
		process(rclk,rstn)
		variable iraddr	:integer range 0 to len-1;
		begin
			if rising_edge(rclk) then
				if(rstn='0')then
					rdb<='0';
				elsif(sys_ce = '1')then
					iraddr:=conv_integer(rdaddr);
					rdb<=wrote(iraddr);
				end if;
			end if;
		end process;
	end generate;

	busy<='0';

	full<=fr_cnt(awidth) when fillrange/=0 else '0';

	rd<=	(rdb and (not clr) and mask) when masken='1' else (rdb and (not clr));
end rtl;
