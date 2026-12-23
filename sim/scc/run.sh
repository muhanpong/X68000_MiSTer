#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# The SCC with HAS_RR3 (the X68030MMU build) and NetBSD's mouse sequence.
# Without HAS_RR3 the same sequence must fail (pointer, RR0 and RR3).
# needs ghdl; build files go to $SIMDIR (default build/ here)
set -e
cd "$(dirname "$0")"
B=${SIMDIR:-build}; mkdir -p "$B"; O="--std=08 -fsynopsys -frelaxed --workdir=$B"
ghdl -a $O ../../rtl/SCC/sccreg.vhd ../../rtl/SCC/scc.vhd tb_rr3.vhd
ghdl --elab-run $O tb_rr3 --ieee-asserts=disable --stop-time=20ms 2>&1 | grep "PASS" || { echo FAIL; exit 1; }
if ghdl --elab-run $O tb_rr3 -gHAS_RR3=0 --ieee-asserts=disable --stop-time=20ms > "$B/rr3_0.log" 2>&1; then echo "FAIL: passes without HAS_RR3"; exit 1; fi
echo "without HAS_RR3 it fails, as expected: $(grep -m1 -o "failure): .*" "$B/rr3_0.log")"
