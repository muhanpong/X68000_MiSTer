#!/bin/sh
# x68k_video_window with X68030 defined (sim/video_window/tb.sv) against the
# same file without it. Needs verilator 5.x.
# Usage: run.sh [clocks] [seed]
set -e
cd "$(dirname "$0")"
OUT=${OUT:-build}
mkdir -p "$OUT"
# the reference: the X68030 branches never taken, the module renamed
sed -e 's/ifdef X68030/ifdef X68030_NEVER/; s/ifndef X68030/ifndef X68030_NEVER/' \
    -e 's/module x68k_video_window/module ref_video_window/' \
    ../../rtl/VIDEO/x68k_video_window.sv > "$OUT/ref_video_window.sv"
verilator --binary -Wno-fatal -Wno-lint -Wno-style --timing +define+X68030 \
    --top-module tb -Mdir "$OUT/obj" tb.sv ../../rtl/VIDEO/x68k_video_window.sv \
    "$OUT/ref_video_window.sv" > "$OUT/build.log" 2>&1 || { cat "$OUT/build.log"; exit 1; }
"$OUT/obj/Vtb" +clocks=${1:-1000000} +seed=${2:-1}
