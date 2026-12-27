#!/bin/sh
# ap030_cache_big (the X68030MMU build's first-level caches) against a memory
# with another bus master.  Needs verilator 5.x.
set -e
cd "$(dirname "$0")"
mkdir -p build
for c in "7 1" "6 1" "8 3"; do set -- $c
verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style -Wno-WIDTH -GLB=$1 -GFC_BITS=$2 --top-module tb --Mdir build/o$1 -o t tb.sv ../../rtl/AP68030/ap030_cache_big.v > build/b$1.log 2>&1 || { grep "%Error" build/b$1.log | head; exit 1; }
done
rm -f build/r*.log
for c in 7 6 8; do for s in 1 2; do build/o$c/t +seed=$s +verilator+seed+$s > build/r$c$s.log & done; done; wait
grep -hv "^-" build/r*.log
[ "$(cat build/r*.log | grep -c PASS)" = 6 ] && echo "ALL PASS" || { echo "FAILURES"; exit 1; }
