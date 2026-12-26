#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# The X68030 IPL ROM's SCSI IOCS (run by Musashi) against the RTL: the SPC
# (rtl/x68030/mb89352.v), the level-1 merger (x68030_int1.v) and diskemu
# with LEAN 1 and SCSI0 1 as in the X68030 build.  See tb.cpp.
# usage: run.sh [-v] [-x] IPLROM30.DAT   (or IPLROM30=... run.sh)
#   LUN0_ONLY=1 WBUF=1 run.sh ...: diskemu as in the X68030MMU build
#   -v: each call, transfer and image access; -x: stop at the first failure
# Needs ghdl (with synth), verilator 5.x, git (fetches Musashi), a C compiler,
# python3.
# Build files go to $SIMDIR (default build/ here).
set -e
cd "$(dirname "$0")"
HERE=$(pwd)
R=$HERE/../../rtl
B=${SIMDIR:-$HERE/build}
LUN0_ONLY=${LUN0_ONLY:-0}
WBUF=${WBUF:-0}
export LUN0_ONLY
MUSASHI_REV=313ebf1bd9f4d0d93341eb5ce21fd8a119e9dbdd
mkdir -p "$B"

# Musashi, built with interrupt acknowledge and instruction hook callbacks
if [ ! -f "$B/libmusashi.a" ]; then
	[ -d "$B/Musashi" ] || git clone -q https://github.com/kstenerud/Musashi.git "$B/Musashi"
	git -C "$B/Musashi" checkout -q $MUSASHI_REV
	M=$B/Musashi
	(cd "$M" && cc -o m68kmake m68kmake.c && ./m68kmake . m68k_in.c > /dev/null)
	MF="-O2 -I$M -DM68K_EMULATE_INT_ACK=1 -DM68K_INSTRUCTION_HOOK=1"
	for f in m68kcpu m68kops m68kdasm softfloat/softfloat; do
		cc $MF -c "$M/$f.c" -o "$B/$(basename $f).o"
	done
	ar rcs "$B/libmusashi.a" "$B/m68kcpu.o" "$B/m68kops.o" "$B/m68kdasm.o" "$B/softfloat.o"
fi

# diskemu (VHDL) to Verilog, with the X68030 build's generics
G="--std=08 -frelaxed -fsynopsys -Wno-hide -Wno-shared -Wno-binding"
DEPS="$HERE/../diskemu/sim_altram.vhd $R/FDC/FDC_timing.vhd $R/LIB/CRCGENN.vhd $R/LIB/signext.vhd \
	$R/LIB/sftgen.vhd $R/FDC/fmmod.vhd $R/FDC/mfmmod.vhd $R/FDC/fmdem.vhd $R/FDC/mfmdem.vhd \
	$R/diskemu/wrotecont.vhd $R/diskemu/sramcont.vhd $R/diskemu/sasidev.vhd \
	$R/diskemu/tracktable.vhd $R/diskemu/mkgapsync.vhd $R/diskemu/FDemu.vhd $R/diskemu/diskemu.vhd"
(cd "$B" && ghdl -a $G $DEPS && ghdl synth $G -gLEAN=1 -gSCSI0=1 -gLUN0_ONLY=$LUN0_ONLY -gWBUF=$WBUF --out=verilog diskemu > diskemu_ghdl.v 2> synth.log) \
	|| { tail -20 "$B/synth.log"; exit 1; }
# instance nets that GHDL named like a port or signal (see the script)
python3 "$HERE/ghdl_dupnames.py" "$B/diskemu_ghdl.v" "$B/diskemu.v" > "$B/dupnames.log"

# .v as Verilog-2005: GHDL's output has signals named like SystemVerilog keywords
verilator --cc --exe --build -j 4 -O2 +1364-2005ext+v -Wno-fatal -Wno-lint -Wno-style -Wno-WIDTH -Wno-MULTIDRIVEN \
	-GTICK=4 -GWAITMAX=22\'h3fff --top-module scsi_top --Mdir "$B/obj" -o Vscsi_top \
	-CFLAGS "-O1 -I$B/Musashi -DLUN0_ONLY=$LUN0_ONLY" -LDFLAGS "$B/libmusashi.a -lm" \
	"$HERE/scsi_top.v" "$R/x68030/mb89352.v" "$R/x68030/x68030_int1.v" "$R/x68030/scsi_wbuf.v" "$B/diskemu.v" "$HERE/tb.cpp" \
	> "$B/build.log" 2>&1 || { grep -E "^%Error|error:" "$B/build.log" | head -20; exit 1; }

"$B/obj/Vscsi_top" "$@"
