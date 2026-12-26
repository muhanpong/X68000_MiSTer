#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Masked writes at the memory controller's processor port (GHDL).
# usage: sim/gvram_rmw/run.sh [operations [seeds [RMWCHK]]]; with RMWCHK 0 it must fail
cd "$(dirname "$0")/../.." || exit 1
ROOT=$(pwd)
W=${SIMDIR:-${TMPDIR:-/tmp}/x68k_sim_gvram_rmw}/r${3:-1}
rm -rf "$W"; mkdir -p "$W"; cd "$W" || exit 1
G="--std=08 -frelaxed -fsynopsys -fexplicit -Wno-hide -Wno-shared"
# "3downto" is not VHDL to GHDL
sed 's/3downto/3 downto/' "$ROOT/rtl/memory/cachecont.vhd" > cachecont.vhd
M=$ROOT/rtl/memory
ghdl -a $G "$ROOT/sim/gvram_rmw/stubs.vhd" "$M/cachesel.vhd" "$M/cereg.vhd" "$M/vrcack.vhd" "$M/cacheext.vhd" "$M/SDRAMC.vhd" cachecont.vhd "$M/memcont.vhd" "$ROOT/sim/gvram_rmw/tb.vhd" || exit 1
ghdl -e $G tb || exit 1
s=1
while [ $s -le "${2:-3}" ]; do
	ghdl -r $G tb -gSEED=$s -gNOPS="${1:-20000}" -gRMWCHK="${3:-1}" --ieee-asserts=disable > $s.log 2>&1 &
	s=$((s+1))
done
wait
grep -h "PASS\|FAIL\|failure\|error" ./*.log
[ "$(cat ./*.log | grep -c 'PASS')" = "${2:-3}" ] || exit 1
