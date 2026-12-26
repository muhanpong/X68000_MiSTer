#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# The X68030MMU build's write buffer for the SCSI disks (rtl/x68030/scsi_wbuf.v)
# in diskemu, down to the framework's hps_io: random READs and WRITEs (6 and
# 10 byte commands, 1 to 275 sectors, five IDs), WRITEs broken off by a bus
# reset with other commands right behind them, slow initiators and SD cards.
# With WBUF 1 every image must hold a command's data when its status comes,
# and every read must see all writes before it.  WBUF 0 (the one-sector
# buffers) runs the first tests only for comparison.
# usage: run.sh [commands] [seeds]
# Needs ghdl (with synth), verilator 5.x, python3.  Build files go to $SIMDIR
# (default build/ here).
set -e
cd "$(dirname "$0")"
HERE=$(pwd); R=$HERE/../../rtl; B=${SIMDIR:-$HERE/build}; N=${1:-300}; K=${2:-4}
G="--std=08 -frelaxed -fsynopsys -Wno-hide -Wno-shared -Wno-binding"
DEPS="$HERE/../diskemu/sim_altram.vhd $R/FDC/FDC_timing.vhd $R/LIB/CRCGENN.vhd $R/LIB/signext.vhd \
	$R/LIB/sftgen.vhd $R/FDC/fmmod.vhd $R/FDC/mfmmod.vhd $R/FDC/fmdem.vhd $R/FDC/mfmdem.vhd \
	$R/diskemu/wrotecont.vhd $R/diskemu/sramcont.vhd $R/diskemu/sasidev.vhd \
	$R/diskemu/tracktable.vhd $R/diskemu/mkgapsync.vhd $R/diskemu/FDemu.vhd $R/diskemu/diskemu.vhd"
mkdir -p "$B"
# hps_io.sv for Verilator: its PS/2 registers declared above their use, and no starting value for a
# process's own registers (Verilator runs those at every clock; all are 0, which is its own start)
sed -E -e '/^localparam DW = /i reg kbd_rd, kbd_we, mouse_rd, mouse_we; reg [7:0] kbd_data, mouse_data; wire [8:0] kbd_data_host, mouse_data_host;' \
	-e '/^\t+reg/s/ *= *0\b//g' "$R/../sys/hps_io.sv" > "$B/hps_io.sv"
W=$R/x68030/scsi_wbuf.v; [ -n "$WBUF_V" ] && W=$WBUF_V
build() {
	mkdir -p "$B/$1"; cd "$B/$1"
	ghdl -a $G $DEPS
	ghdl synth $G -gLEAN=1 -gSCSI0=1 -gLUN0_ONLY=1 -gSLOTSIZE=1 -gWBUF=$1 --out=verilog diskemu > d0.v 2> synth.log || { tail -20 synth.log; return 1; }
	python3 "$HERE/../x68030_scsi/ghdl_dupnames.py" d0.v diskemu.v > dup.log
	verilator --cc --exe --build -j 2 -O2 +1364-2005ext+v -Wno-fatal -Wno-lint -Wno-style -Wno-WIDTH -Wno-MULTIDRIVEN \
		-O3 --x-assign fast --x-initial fast --noassert -CFLAGS -O2 --top-module top --Mdir obj -o tb "$HERE/top.sv" "$B/hps_io.sv" "$W" diskemu.v "$HERE/tb.cpp" > build.log 2>&1 \
		|| { grep -E "%Error|error:" build.log | head -20; return 1; }
}
(build 0) & a=$!; (build 1) & b=$!; wait $a; wait $b
rm -f "$B"/1/run*.log
echo "== WBUF 0"; "$B/0/obj/tb" 0 1 0 || true
echo "== WBUF 1"
i=1; while [ $i -le $K ]; do "$B/1/obj/tb" $N $i 1 > "$B/1/run$i.log" 2>&1 & i=$((i+1)); done; wait
cat "$B"/1/run*.log | cut -c1-200 | head -60
[ "$(cat "$B"/1/run*.log | grep -c '^PASS')" = "$K" ] && echo PASS || { echo FAIL; exit 1; }
