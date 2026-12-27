#!/bin/sh
# x68030_l2 (the X68030MMU build's second-level cache) against a reference
# memory, at each processor speed: 128 KB (as in that build) and 16 KB.
# Needs verilator 5.x.
set -e
cd "$(dirname "$0")"
mkdir -p build
for b in 12 9; do verilator --cc --exe --build -O3 -Wno-fatal -Wno-lint -GSB=$b --Mdir build/o$b -o tb ../../rtl/x68030/x68030_l2.v "$PWD/tb.cpp" > build/build$b.log 2>&1 || { grep -E "%Error|error:" build/build$b.log | head; exit 1; }; done
rm -f build/r*.log
fail=0
for b in 12 9; do for s in 0 1 2 3; do for r in "12345 12" "777 1000"; do build/o$b/tb $s ${1:-300000} $r > build/r$b$s${r% *}.log & done; done; wait; done
for b in 12 9; do echo "$((32 << b >> 10)) KB"; cat build/r$b[0-3]*.log; done; [ "$(cat build/r*.log | grep -c PASS)" = 16 ] || fail=1
[ $fail = 0 ] && echo "ALL PASS" || { echo "FAILURES"; exit 1; }
