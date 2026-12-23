#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Address and data writes in quick succession to IKAOPM and JT51 (tb_race.sv).
# Needs Verilator 5. Build files go to $SIMDIR (default /tmp/x68030_sim_ikaopm).
R=$(cd "$(dirname "$0")/../.." && pwd)
W=${SIMDIR:-/tmp/x68030_sim_ikaopm}; mkdir -p "$W"
verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style -Wno-WIDTH -Wno-TIMESCALEMOD -Wno-PINMISSING \
	--timescale 1ns/1ps --top-module tb --Mdir "$W/obj" -o tb "$R/sim/ikaopm/tb_race.sv" \
	"$R"/rtl/sound/IKAOPM/*.v "$R"/rtl/sound/jt51/jt51*.v > "$W/build.log" 2>&1 || { grep "%Error" "$W/build.log"; exit 1; }
OUT=$("$W/obj/tb"); echo "$OUT" | grep -v finish; echo "$OUT" | grep -q "^PASS"
