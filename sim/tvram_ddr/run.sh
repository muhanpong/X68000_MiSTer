#!/bin/sh
# rtl/memory/tvram_ddr.sv with DOUT_REG 0 (X68000 build) and 1 (X68030 build:
# DDR read data through a falling- and a rising-edge register) against a
# reference memory and a DDR model with random waitrequest, latency and beat
# gaps. Both runs must pass and see the same data (same hash). Needs Verilator.
# usage: run.sh [ops] [seed]
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
W=${SIMDIR:-/tmp/x68030_sim_tvram_ddr}
OPS=${1:-20000}; SEED=${2:-1}
rm -rf "$W"; mkdir -p "$W"
rc=0; H=""
for R in 0 1; do
    verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style --top-module tb -GDOUT_REG=$R \
        --Mdir "$W/obj$R" -o tb "$ROOT/sim/tvram_ddr/tb.sv" "$ROOT/rtl/memory/tvram_ddr.sv" \
        > "$W/build$R.log" 2>&1 || { tail -20 "$W/build$R.log"; echo FAIL; exit 1; }
    OUT=$("$W/obj$R/tb" +ops=$OPS +seed=$SEED 2>&1)
    echo "$OUT" | grep -E 'ERROR' | head -5
    L=$(echo "$OUT" | grep DONE); echo "$L"
    echo "$L" | grep -q ' errors=0$' || rc=1
    H="$H $(echo "$L" | sed -n 's/.*hash=\([0-9a-f]*\).*/\1/p')"
done
set -- $H
[ "$1" = "$2" ] || { echo "hash differs: $1 $2"; rc=1; }
[ $rc = 0 ] && echo PASS || echo FAIL
exit $rc
