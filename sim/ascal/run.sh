#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# The framework's scaler against the X68030 build's copy (GHDL 4, Verilator 5).
# Both go through ghdl --synth, as ascal lets integers wrap in ways a VHDL
# simulator stops at. cases.txt: one line of tb.cpp's arguments per case.
# usage: sim/ascal/run.sh [cases file] [jobs]
cd "$(dirname "$0")/../.." || exit 1
ROOT=$(pwd)
CASES=${1:-$ROOT/sim/ascal/cases.txt}; J=${2:-3}
W=${SIMDIR:-/tmp/x68030_sim_ascal}
F="--std=08 -frelaxed -Wno-hide -Wno-shared -Wno-nowrite"
for v in ref new; do
	[ $v = ref ] && s=$ROOT/sys/ascal.vhd || s=$ROOT/rtl/x68030/ascal_030.vhd
	rm -rf "${W:?}/$v"; mkdir -p "$W/$v"; cd "$W/$v" || exit 1
	sed "s/NAME_wrap/${v}_wrap/g" "$ROOT/sim/ascal/wrap.vhd" > wrap.vhd
	{ ghdl -a $F "$s" && ghdl -a $F wrap.vhd && ghdl --synth $F --out=verilog ${v}_wrap > g.v; } 2> log || { grep -i error log; echo FAIL; exit 1; }
	sed "s/\bascal_[0-9a-f_]*\b/${v}_ascal/g" g.v > m.v
done
rm -rf "${W:?}/obj"
verilator --cc --exe --build -j 2 -O3 -CFLAGS "-O2 -w" --x-initial 0 --x-assign 0 -Wno-fatal -Wno-lint -Wno-style \
	-Wno-MULTIDRIVEN --top-module top --Mdir "$W/obj" "$ROOT/sim/ascal/top.v" "$W/ref/m.v" "$W/new/m.v" \
	"$ROOT/sim/ascal/tb.cpp" > "$W/build.log" 2>&1 || { tail -30 "$W/build.log"; echo FAIL; exit 1; }
xargs -P "$J" -L 1 sh -c 'r=$("$0" "$@" | tr "\n" " "); echo "[$*] $r"' "$W/obj/Vtop" < "$CASES" | sort -t[ -k2 -n > "$W/out.txt"
cat "$W/out.txt"
[ "$(grep -c ' PASS $' "$W/out.txt")" = "$(grep -c . "$CASES")" ] && echo PASS || { echo FAIL; exit 1; }
