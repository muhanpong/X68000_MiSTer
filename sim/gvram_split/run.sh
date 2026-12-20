#!/bin/sh
# gvram_ctrl's per-plane fill address copies (BSPLIT 1) against the shared
# fill address, under random reads, CPU writes and clears (GHDL).
set -e
cd "$(dirname "$0")"
W=build; rm -rf $W; mkdir -p $W
G="ghdl -a --std=08 -frelaxed -fsynopsys --workdir=$W"
$G stubs.vhd ../../rtl/memory/vrcack.vhd ../../rtl/memory/gvram_ctrl.vhd tb.vhd
ghdl -e --std=08 -frelaxed -fsynopsys --workdir=$W tb
ghdl -r --std=08 -frelaxed -fsynopsys --workdir=$W tb --stop-time=4100us 2>&1 | grep -v "^.*:(assertion note)" | tail -5
