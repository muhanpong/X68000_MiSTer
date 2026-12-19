#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Lockstep bench, from the MillieX68000 Pocket port (sim/jt51): the core's jt51
# (rtl/sound/jt51, renamed ref_*) against the X68030 build's patched copy
# (rtl/sound/jt51_030), on one random register stimulus, every output compared
# on every clock. Needs Icarus Verilog.
# usage: run.sh <clocks> <seed>. Prints PASS and exits 0 on zero mismatches.
[ $# -eq 2 ] || { echo "usage: run.sh <clocks> <seed>"; exit 2; }
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
W=${SIMDIR:-/tmp/x68030_sim_jt51}
fail() { echo FAIL; exit 1; }
rm -rf "$W/ref"; mkdir -p "$W/ref"
for f in "$ROOT"/rtl/sound/jt51/*.v; do sed 's/\bjt51/ref_jt51/g' "$f" > "$W/ref/ref_$(basename "$f")"; done
iverilog -g2005 -o "$W/tb_$2.vvp" -s tb "$ROOT/sim/jt51/tb_lockstep.v" "$W"/ref/*.v "$ROOT"/rtl/sound/jt51_030/*.v || fail
OUT=$(vvp -n "$W/tb_$2.vvp" +clocks=$1 +seed=$2 2>&1) || { echo "$OUT"; fail; }
echo "$OUT"
echo "$OUT" | grep -q ' mismatches=0$' && echo PASS || fail
