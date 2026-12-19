#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# x68k_video_clock: full PLL writer against the cut-down one (Verilator 5).
# usage: sim/pll_cfg/run.sh [seed]
cd "$(dirname "$0")/../.." || exit 1
ROOT=$(pwd)
W=${TMPDIR:-/tmp}/x68k_sim_pll_cfg
rm -rf "$W"; mkdir -p "$W"
verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style --top-module tb -Mdir "$W" \
	-DALTERA_RESERVED_QIS -Wno-TIMESCALEMOD --timescale 1ps/1ps \
	"$ROOT/sim/pll_cfg/tb.sv" "$ROOT/sim/pll_cfg/models.v" "$ROOT/rtl/VIDEO/x68k_video_clock.sv" \
	"$ROOT/sys/pll_cfg/pll_cfg.v" "$ROOT/sys/pll_cfg/altera_pll_reconfig_top.v" \
	"$ROOT/sys/pll_cfg/altera_pll_reconfig_core.v" "$ROOT/rtl/VIDEO/pll_cfg_c.v" > "$W/build.log" 2>&1 \
	|| { tail -30 "$W/build.log"; echo FAIL; exit 1; }
OUT=$("$W/Vtb" +seed=${1:-1} 2>&1)
echo "$OUT" | tail -12
echo "$OUT" | grep -q '^PASS'
