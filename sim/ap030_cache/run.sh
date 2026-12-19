#!/bin/sh
# Lockstep: rtl/AP68030/ap030_cache.v (tags in an MLAB, one-clock write
# delay) against the vendored original with tags in flip-flops (from git,
# commit 0255c4a), for the data cache (FC_BITS 3) and the instruction cache
# (FC_BITS 1). Needs Verilator and git. usage: run.sh [clocks] [seed]
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
W=${SIMDIR:-/tmp/x68030_sim_ap030_cache}
CLK=${1:-1000000}; SEED=${2:-1}
rm -rf "$W"; mkdir -p "$W"
git -C "$ROOT" show 0255c4a:rtl/AP68030/ap030_cache.v | sed 's/module ap030_cache/module ref_ap030_cache/' > "$W/ref_ap030_cache.v" || exit 1
rc=0
for FC in 3 1; do
    verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style --top-module tb -GFC_BITS=$FC \
        --Mdir "$W/obj$FC" -o tb "$ROOT/sim/ap030_cache/tb.sv" "$W/ref_ap030_cache.v" \
        "$ROOT/rtl/AP68030/ap030_cache.v" > "$W/build$FC.log" 2>&1 || { tail -20 "$W/build$FC.log"; echo FAIL; exit 1; }
    OUT=$("$W/obj$FC/tb" +clocks=$CLK +seed=$SEED 2>&1)
    echo "FC_BITS $FC: $(echo "$OUT" | grep -E 'DONE|MISMATCH' | head -5)"
    echo "$OUT" | grep -q ' mismatches=0$' || rc=1
done
[ $rc = 0 ] && echo PASS || echo FAIL
exit $rc
