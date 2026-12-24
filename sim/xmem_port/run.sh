#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# x68030_xmem and tvram_ddr's xm port: data, and how long xm_dout is still
# around the edge that takes it (see tb.sv).  Needs Verilator 5.
# usage: run.sh [requests]
cd "$(dirname "$0")" || exit 1
W=${SIMDIR:-/tmp/x68030_sim_xmem_port}; R=../../rtl; mkdir -p "$W"
verilator --binary --timing -j 2 -O2 -Wno-fatal -Wno-lint -Wno-style -DX68030_XMEM -DX68030_NIC --top-module tb --Mdir "$W/obj" -o tb \
	tb.sv $R/x68030/x68030_xmem.v $R/memory/tvram_ddr.sv > "$W/build.log" 2>&1 || { grep "%Error" "$W/build.log" | head; echo FAIL; exit 1; }
for s in 1 2 3; do "$W/obj/tb" +ops=${1:-20000} +seed=$s | grep -v finish > "$W/$s.txt" & done; wait
cat "$W"/[123].txt
[ "$(cat "$W"/[123].txt | grep -c '^PASS')" = 3 ]
