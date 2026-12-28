#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# cacheext with the toggle that counts the CPU side's clocks arriving late: see
# tb_clk.vhd. It must work with every delay the constraints allow (up to 25 ns),
# with the flags as runs (X68030 builds) and as a bit a word (X68000).
# (Up to cb5e3d3 the clock itself was sampled: with its edges arriving at 12.3
# and 12.7 ns no block ever had a word.)
# Needs GHDL.
cd "$(dirname "$0")/../.." || exit 1
ROOT=$(pwd); W=${SIMDIR:-/tmp/x68030_sim_cacheclk}; rm -rf "$W"; mkdir -p "$W"
tr -d '\r' < rtl/memory/cacheext.vhd | sed \
	-e 's/^\tfillrange\t:integer\t:=0$/\tfillrange\t:integer\t:=0; dt :time := 0 ps/' \
	-e 's/^signal\tstgl_q.*/&\nsignal\tstgl_d\t:std_logic\t:='"'0'"';/' -e 's/stgl_q<=stgl;/stgl_q<=stgl_d;/' \
	-e "s/^\tbusy<='0';/&\n\tstgl_d<=transport stgl after dt;/" > "$W/cacheext.vhd"
[ "$(grep -c 'stgl_d' "$W/cacheext.vhd")" = 3 ] || { echo "the delay did not go in"; exit 1; }
cd "$W" || exit 1
G="--std=93c -frelaxed -fsynopsys -fexplicit"
ghdl -a $G cacheext.vhd "$ROOT/sim/cacheext/tb_clk.vhd" && ghdl -e $G tb_clk || { echo FAIL; exit 1; }
for f in 1 0; do for d in 500 6000 12300 12700 18000 24000; do for p in 0 1; do
	ghdl -r $G tb_clk -gfill=$f -gdtps=$d -gphase=$p --ieee-asserts=disable 2>&1 | sed 's/.*EARLY/EARLY/' | sort | uniq -c | sed 's/^ *1 fill/fill/'
done; done; done | tee t.txt
[ "$(grep -c 'never had a word 0 of 200' t.txt)" = 24 ] && ! grep -q EARLY t.txt && echo PASS || { echo FAIL; exit 1; }
