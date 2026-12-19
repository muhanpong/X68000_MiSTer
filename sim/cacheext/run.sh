#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# cacheext fillrange=1 against the bit map (GHDL). usage: sim/cacheext/run.sh <seed> [ram clocks [order]]
cd "$(dirname "$0")/../.." || exit 1
ROOT=$(pwd)
W=${TMPDIR:-/tmp}/x68k_sim_cacheext/$1_${3:-0}
fail() { echo FAIL; exit 1; }
rm -rf "$W"; mkdir -p "$W"; cd "$W" || fail
G="--std=93c -frelaxed -fsynopsys -fexplicit"
ghdl -a $G "$ROOT/rtl/memory/cacheext.vhd" "$ROOT/sim/cacheext/tb_cacheext.vhd" || fail
ghdl -e $G tb_cacheext || fail
OUT=$(ghdl -r $G tb_cacheext -gSEED=$1 -gNCYC=${2:-200000} -gORDER=${3:-0} --ieee-asserts=disable 2>&1)
RC=$?
echo "$OUT" | grep -v "fill out of order" | tail -20
echo "$OUT" | grep -c "fill out of order" | sed 's/^/out-of-order warnings: /'
[ $RC -eq 0 ] && echo "$OUT" | grep -q '^PASS' || fail
