#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# cacheext with the clock (clktgl 0) or the toggle (clktgl 1) arriving late:
# see tb_clk.vhd. clktgl 1 must work with every delay the constraints allow
# (up to 25 ns); clktgl 0 is run at a harmless and at a fatal one to show both.
# Needs GHDL.
cd "$(dirname "$0")/../.." || exit 1
ROOT=$(pwd); W=${SIMDIR:-/tmp/x68030_sim_cacheclk}; rm -rf "$W"; mkdir -p "$W"
tr -d '\r' < rtl/memory/cacheext.vhd | sed \
	-e 's/^\tclktgl\t:integer\t:=0$/\tclktgl\t:integer\t:=0; dr,df,dt :time := 0 ps/' \
	-e 's/^signal\tredge.*/&\nsignal\trclk_l,stgl_d\t:std_logic\t:='"'0'"';/' \
	-e 's/srclk<=rclk;/srclk<=rclk_l;/' -e 's/stgl_q<=stgl;/stgl_q<=stgl_d;/' \
	-e "s/^\tbusy<='0';/&\n\tprocess(rclk) begin if rclk='1' then rclk_l<=transport '1' after dr; else rclk_l<=transport '0' after df; end if; end process;\n\tstgl_d<=transport stgl after dt;/" > "$W/cacheext.vhd"
cd "$W" || exit 1
G="--std=93c -frelaxed -fsynopsys -fexplicit"
ghdl -a $G cacheext.vhd "$ROOT/sim/cacheext/tb_clk.vhd" && ghdl -e $G tb_clk || { echo FAIL; exit 1; }
run() { ghdl -r $G tb_clk -gtgl=$1 -gdrps=$2 -gdfps=$3 -gdtps=$4 -gphase=${5:-0} --ieee-asserts=disable 2>&1 | sed 's/.*EARLY/EARLY/' | sort | uniq -c | sed 's/^ *1 tgl/tgl/'; }
echo "the clock sampled:"; run 0 5000 5200 0; run 0 12300 12700 0; run 0 12700 12300 0
echo "the toggle:"; for d in 500 6000 12300 12700 18000 24000; do for p in 0 1; do run 1 5000 5200 $d $p; done; done | tee t.txt
[ "$(grep -c 'never had a word 0 of 200' t.txt)" = 12 ] && ! grep -q EARLY t.txt && echo PASS || { echo FAIL; exit 1; }
