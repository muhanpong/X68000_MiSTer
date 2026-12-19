#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Lockstep bench (GHDL): rtl/DMAC/DMA63450.vhd against the shared-engine
# DMA63450_shared.vhd that the X68030 build uses, clock for clock, every output port.
# usage: sim/dma/run.sh <seed> <clocks> [cemode]
#   cemode 0: ce high, with random low stretches (default); 1: ce one clock in four, as sys_ce.
# The reference copies are made from rtl/DMAC at run time: entity renamed to
# DMA63450_orig, bwtotal's range widened by one (a time-0 delta glitch), and the
# 2-bit bytecnt sums wrapped mod 4 as synthesis does (GHDL stops on the range).
[ $# -ge 2 ] || { echo "usage: run.sh <seed> <clocks> [cemode]"; exit 2; }
CEMODE=${3:-0}
cd "$(dirname "$0")/../.." || exit 1
ROOT=$(pwd)
W=${TMPDIR:-/tmp}/x68k_sim_dma/ce${CEMODE}_$1
fail() { echo FAIL; exit 1; }
rm -rf "$W"; mkdir -p "$W"
tr -d '\r' < rtl/DMAC/DMA63450.vhd | sed -e 's/\bDMA63450\b/DMA63450_orig/g' \
    -e 's/bwtotal\t:integer range 0 to/bwtotal\t:integer range -1 to/' > "$W/DMA63450_orig.vhd"
tr -d '\r' < rtl/DMAC/dma1ch.vhd | sed -e 's/bytecnt<=bytecnt+\([12]\);/bytecnt<=(bytecnt+\1) mod 4;/' > "$W/dma1ch_orig.vhd"
grep -q 'range -1 to' "$W/DMA63450_orig.vhd" && [ "$(grep -c 'mod 4;' "$W/dma1ch_orig.vhd")" -eq 3 ] || fail
cd "$W" || fail
ghdl -a --std=93c -frelaxed -fsynopsys -fexplicit -Wno-hide "$ROOT/rtl/LIB/g_srff.vhd" dma1ch_orig.vhd DMA63450_orig.vhd \
    "$ROOT/rtl/DMAC/dmach.vhd" "$ROOT/rtl/DMAC/DMA63450_shared.vhd" "$ROOT/sim/dma/tb_lockstep.vhd" || fail
ghdl -e --std=93c -frelaxed -fsynopsys -fexplicit -Wno-hide tb_lockstep || fail
OUT=$(ghdl -r --std=93c -frelaxed -fsynopsys -fexplicit -Wno-hide tb_lockstep -gSEED=$1 -gNCYC=$2 -gCEMODE=$CEMODE --ieee-asserts=disable 2>&1)
RC=$?
echo "$OUT"
[ $RC -eq 0 ] && echo "$OUT" | grep -q '^PASS' || fail
