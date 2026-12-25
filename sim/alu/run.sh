#!/bin/sh
# ap030_alu_lean (the X68030MMU build's ALU) against ap030_alu.  Needs verilator 5.x.
set -e
cd "$(dirname "$0")"
mkdir -p build
A=../../rtl/AP68030
verilator --cc --exe --build -O3 -Wno-fatal -Wno-lint -Wno-style -I$A --Mdir build/obj --top-module alutb tb.v $A/ap030_alu.v $A/ap030_alu_lean.v "$PWD/tb.cpp" -o t > build/build.log 2>&1 || { grep -E "%Error|error:" build/build.log | head; exit 1; }
build/obj/t
