#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# vidcont's spr_y_reg: the sprite layer's output with the line offset taken
# from a register against the original (GHDL 4, Verilator 5).
# usage: sim/sprite_line/run.sh [lines per seed]
cd "$(dirname "$0")/../.." || exit 1
ROOT=$(pwd); N=${1:-4000}
W=${SIMDIR:-/tmp/x68030_sim_sprite_line}
F="--std=08 -frelaxed -fsynopsys -Wno-hide -Wno-shared -Wno-nowrite"
for v in "ref 0 0" "new 1 0" "bad 1 1"; do
	set -- $v
	rm -rf "${W:?}/$1"; mkdir -p "$W/$1"; cd "$W/$1" || exit 1
	sed "s/NAME/$1/g; s/REG)/$2)/; s/NLATE/$3/" "$ROOT/sim/sprite_line/wrap.vhd" > wrap.vhd
	S=$ROOT/rtl/SPRITE
	{ ghdl -a $F $S/ramreg.vhd $S/sline.vhd $S/sprregs.vhd $S/sprram.vhd $S/spritec.vhd "$ROOT/rtl/VIDEO/vc_compositor.vhd" "$ROOT/rtl/VIDEO/vidcont.vhd" wrap.vhd &&
	  ghdl --synth $F --out=verilog "$1_wrap" > g.v; } 2> log || { grep -i error log; echo FAIL; exit 1; }
	# every module but the RAMs and the wrapper gets the copy's name; ramreg's port \reg becomes reg_q
	M=$(sed -n 's/^module \([a-z0-9_]*\).*/\1/p' g.v | grep -v _wrap)
	E='s/\\reg /reg_q /g'
	for m in $M; do E="$E; s/^\\(module\\|  *\\)\\( *\\)$m\\b/\\1\\2$1_$m/"; done
	sed "$E" g.v > m.v
done
rm -rf "${W:?}/obj"
verilator --cc --exe --build -j 2 -O3 -CFLAGS "-O2 -w" --x-initial 0 --x-assign 0 -Wno-fatal -Wno-lint -Wno-style \
	-Wno-MULTIDRIVEN --top-module top --Mdir "$W/obj" "$ROOT/sim/sprite_line/top.v" "$ROOT/sim/sprite_line/ram.v" \
	"$W/ref/m.v" "$W/new/m.v" "$W/bad/m.v" "$ROOT/sim/sprite_line/tb.cpp" > "$W/build.log" 2>&1 || { tail -30 "$W/build.log"; echo FAIL; exit 1; }
for s in 1 2 3; do "$W/obj/Vtop" $s "$N" > "$W/$s.txt" & done; wait
cat "$W/1.txt" "$W/2.txt" "$W/3.txt"
[ "$(cat "$W"/[123].txt | grep -c '^PASS$')" = 3 ] || exit 1
