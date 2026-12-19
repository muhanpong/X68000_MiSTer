#!/bin/sh
# em3802 DIVMUL: recip_div (the MIDI clock interpolation's division as a
# multiply by a reciprocal) against "/" for every 20-bit dividend and every
# rate 1 to 15. The declarations are taken from rtl/sound/midiif/em3802.vhd
# itself (its "recip_div begin" to "recip_div end" lines) into the bench's
# architecture, so this checks the text that is synthesized. Needs ghdl.
set -e
cd "$(dirname "$0")"
OUT=${OUT:-build}
mkdir -p "$OUT"
{
	cat <<'VHD'
library IEEE;
use IEEE.std_logic_1164.all;
USE IEEE.STD_LOGIC_ARITH.ALL;
use IEEE.std_logic_unsigned.all;
entity tb is end tb;
architecture sim of tb is
VHD
	sed -n '/recip_div begin/,/recip_div end/p' ../../rtl/sound/midiif/em3802.vhd | tr -d '\r'
	cat <<'VHD'
begin
	process
		variable bad :integer:=0;
	begin
		for r in 1 to 15 loop
			for x in 0 to 1048575 loop
				if(recip_div(x,r)/=x/r)then
					if(bad<10)then
						report "x=" & integer'image(x) & " r=" & integer'image(r) &
						       " recip_div=" & integer'image(recip_div(x,r)) & " x/r=" & integer'image(x/r);
					end if;
					bad:=bad+1;
				end if;
			end loop;
		end loop;
		if(bad=0)then
			report "PASS: 15 x 1048576 quotients equal";
		else
			report "FAIL: " & integer'image(bad) & " quotients differ" severity failure;
		end if;
		wait;
	end process;
end sim;
VHD
} > "$OUT/tb.vhd"
O="--std=08 -frelaxed -fsynopsys --workdir=$OUT"
ghdl -a $O "$OUT/tb.vhd"
ghdl -e $O tb
ghdl -r $O tb
