#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# The disks' sector buffers, down to the framework's hps_io and a model of the
# MiSTer program: random READs and WRITEs (1 to 275 blocks) against a copy of
# the images, slow initiators and SD cards.
#   wb    the X68030MMU build's write buffer (rtl/x68030/scsi_wbuf.v): five
#         IDs, 6 and 10 byte commands, WRITEs broken off by a bus reset with
#         other commands right behind them.  Every image must hold a
#         command's data when its status comes.
#   d88   the one-sector buffers of the X68030 build (IDs 0 and 2-5)
#   sasi  ... of the X68000 build's SASI disk (256-byte blocks)
#   xdf   ... of the XDF mode: ID 0, and two floppies of 512-byte sectors,
#         asked for as the floppy controller does
# In the last three a sector that was the last one read or written, and is
# then the first one of a write, was once kept in the buffer and never written
# to the image (upstream).  The same tests run on copies with that fault put
# back (old_*), which must show it.
# usage: run.sh [commands] [seeds] [parts, default "wb d88 sasi xdf"]
# Needs ghdl (with synth), verilator 5.x, python3.  Build files go to $SIMDIR
# (default build/ here).  WBUF_V: another scsi_wbuf.v.
set -e
cd "$(dirname "$0")"
HERE=$(pwd); R=$HERE/../../rtl; B=${SIMDIR:-$HERE/build}; N=${1:-60}; K=${2:-2}; P=${3:-wb d88 sasi xdf}
G="--std=08 -frelaxed -fsynopsys -Wno-hide -Wno-shared -Wno-binding"
mkdir -p "$B"
# hps_io.sv for Verilator: its PS/2 registers declared above their use, and no starting value for a
# process's own registers (Verilator runs those at every clock; all are 0, which is its own start)
sed -E -e '/^localparam DW = /i reg kbd_rd, kbd_we, mouse_rd, mouse_we; reg [7:0] kbd_data, mouse_data; wire [8:0] kbd_data_host, mouse_data_host;' \
	-e '/^\t+reg/s/ *= *0\b//g' "$R/../sys/hps_io.sv" > "$B/hps_io.sv"
W=$R/x68030/scsi_wbuf.v; [ -n "$WBUF_V" ] && W=$WBUF_V
# name, LEAN, SCSI0, WBUF
build() {
	mkdir -p "$B/$1/vh"; cd "$B/$1"; rm -f run*.log
	cp $R/FDC/FDC_timing.vhd $R/LIB/CRCGENN.vhd $R/LIB/signext.vhd $R/LIB/sftgen.vhd $R/FDC/fmmod.vhd $R/FDC/mfmmod.vhd $R/FDC/fmdem.vhd $R/FDC/mfmdem.vhd \
		$R/diskemu/*.vhd $R/diskemu_xdf/*.vhd vh/
	case $1 in old_*) python3 - vh/diskemu.vhd vh/diskemu_misterFDC.vhd <<'PY'
import re, sys
n = 0
for p in sys.argv[1:]:
    s = open(p, 'rb').read()
    s, k = re.subn(rb"((?:sasi|fdc)bufwr<='1';\r?\n)\s*wrote:='1';\r?\n(\s*(?:sasi|fdc)done<='1';\r?\n\s*else)", rb'\1\2', s)
    open(p, 'wb').write(s); n += k
assert n == 3, n
PY
	esac
	V="$HERE/../diskemu/sim_altram.vhd"; for f in FDC_timing CRCGENN signext sftgen fmmod mfmmod fmdem mfmdem wrotecont sramcont sasidev tracktable mkgapsync FDemu diskemu; do V="$V vh/$f.vhd"; done
	ghdl -a $G $V
	ghdl synth $G -gLEAN=$2 -gSCSI0=$3 -gLUN0_ONLY=$4 -gSLOTSIZE=1 -gWBUF=$4 --out=verilog diskemu > d0.v 2> synth.log || { tail -20 synth.log; return 1; }
	python3 "$HERE/../x68030_scsi/ghdl_dupnames.py" d0.v diskemu.v > dup.log
	X=
	case $1 in *xdf)
		ghdl -a $G vh/fdc_calclba.vhd vh/diskemu_misterFDC.vhd
		ghdl synth $G -gSCSI0=1 -gSLOTSIZE=1 -gsclkfreq=10 --out=verilog diskemu_misterFDC > x0.v 2>> synth.log || { tail -20 synth.log; return 1; }
		python3 "$HERE/../x68030_scsi/ghdl_dupnames.py" x0.v x1.v >> dup.log
		python3 - x1.v diskemu.v xdf.v <<'PY'
import re, sys		# modules that both files hold: diskemu's; a net named like the signal it copies: not assigned to itself
have = set(re.findall(r'(?m)^module\s+(\w+)', open(sys.argv[2]).read()))
s = re.sub(r'(?ms)^module\s+(\w+).*?^endmodule\n?', lambda m: '' if m.group(1) in have else m.group(0), open(sys.argv[1]).read())
open(sys.argv[3], 'w').write(re.sub(r'(?m)^ *assign (\w+) = \1;.*$', '', s))
PY
		X="+define+XDF xdf.v $HERE/xdf_parts.v";;
	esac
	verilator --cc --exe --build -j 2 -O3 --x-assign fast --x-initial fast --noassert +1364-2005ext+v -Wno-fatal -Wno-lint -Wno-style -Wno-WIDTH -Wno-MULTIDRIVEN \
		-CFLAGS -O2 --top-module top --Mdir obj -o tb "$HERE/top.sv" "$B/hps_io.sv" "$W" diskemu.v $X "$HERE/tb.cpp" > build.log 2>&1 \
		|| { grep -E "%Error|error:" build.log | head -20; return 1; }
}
gen() { case $1 in wb) echo 1 1 1;; *sasi) echo 0 0 0;; *d88) echo 1 1 0;; *xdf) echo 1 1 1;; esac; }
num() { case $1 in *d88) echo 0;; wb) echo 1;; *xdf) echo 2;; *sasi) echo 3;; esac; }
part() {	# one circuit: the build, the runs, and with the old fault
	(build $1 $(gen $1)) || { echo "FAIL $1: build"; return; }
	i=1; while [ $i -le $K ]; do "$B/$1/obj/tb" $N $i $(num $1) > "$B/$1/run$i.log" 2>&1 & i=$((i+1)); done; wait
	[ "$(cat "$B/$1"/run*.log | grep -c '^PASS')" = "$K" ] && r=PASS || r=FAIL
	{ echo "== $1"; cat "$B/$1"/run*.log | cut -c1-200 | head -40; echo "$r $1"; } > "$B/$1/out"
	[ $1 = wb ] && { cat "$B/$1/out"; return; }
	(build old_$1 $(gen $1)) || { echo "FAIL old_$1: build"; return; }
	"$B/old_$1/obj/tb" 0 1 $(num $1) > "$B/old_$1/run1.log" 2>&1 || true
	{ cat "$B/$1/out"; echo "-- $1 with the old fault"; cut -c1-160 "$B/old_$1/run1.log"; grep -q "WRONG" "$B/old_$1/run1.log" || echo "FAIL old_$1: the bench is blind"; } > "$B/$1/out2"; cat "$B/$1/out2"
}
for p in $P; do (part $p) & done > "$B/all.log" 2>&1; wait
cat "$B/all.log"; grep -q "^FAIL" "$B/all.log" && { echo FAIL; exit 1; } || echo "ALL PASS"
