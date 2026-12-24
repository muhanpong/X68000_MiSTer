#!/bin/sh
# x68030_l2 (the X68030MMU build's second-level cache) against a reference
# memory, at each processor speed.  Needs verilator 5.x.
set -e
cd "$(dirname "$0")"
mkdir -p build
verilator --cc --exe --build -O3 -Wno-fatal -Wno-lint --Mdir build -o tb ../../rtl/x68030/x68030_l2.v tb.cpp > build/build.log 2>&1 || { grep -E "%Error|error:" build/build.log | head; exit 1; }
fail=0
for s in 0 1 2 3; do for r in "12345 12" "777 1000"; do build/tb $s ${1:-300000} $r > build/$s${r% *}.log & done; done; wait
cat build/[0-3]*.log; [ "$(cat build/[0-3]*.log | grep -c PASS)" = 8 ] || fail=1
[ $fail = 0 ] && echo "ALL PASS" || { echo "FAILURES"; exit 1; }
