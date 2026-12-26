#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# usage: sim/vreqsync/run.sh [changes [seed]] (GHDL)
cd "$(dirname "$0")/../.." || exit 1
ROOT=$(pwd); W=${SIMDIR:-${TMPDIR:-/tmp}/x68k_sim_vreqsync}
rm -rf "$W"; mkdir -p "$W"; cd "$W" || exit 1
ghdl -a --std=93c "$ROOT/rtl/memory/vreqsync.vhd" "$ROOT/sim/vreqsync/tb.vhd" && ghdl -e --std=93c tb || exit 1
ghdl -r --std=93c tb -gNCHG="${1:-20000}" -gSEED="${2:-1}" --ieee-asserts=disable 2>&1 | tee out.log
grep -q PASS out.log
