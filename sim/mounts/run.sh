#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Image sizes across resets: X68000.sv's own reset and mount block (cut out
# of the file) with the two disk circuits, diskemu (D88, hard disks) and
# diskemu_misterFDC (XDF, DIM).  Images are mounted in the order MiSTer uses
# at start, the core is reset, and each disk is asked for its capacity over
# its SCSI bus; the XDF circuit's idea of the floppy is read inside it.
# usage: run.sh        both settings of diskemu's SLOTSIZE
#   SLOTSIZE 1 (the X68030 builds) must pass; SLOTSIZE 0 (the X68000 build)
#   must show the wrong sizes, which proves that the bench can see them.
# Needs ghdl (with synth), verilator 5.x, python3.  Build files go to build/.
set -e
cd "$(dirname "$0")"
HERE=$(pwd); R=$HERE/../../rtl; B=$HERE/build
mkdir -p "$B"
python3 - "$HERE/../../X68000.sv" "$B/mounts.sv" <<'PY'
import re, sys
s = open(sys.argv[1]).read()
a = s.index('wire [7:0] img_mounted_d;')
b = s.index('////////////////////////////  MT32pi')
# Verilator 5.020 runs a block variable's initial value at every clock; they are all 0, its own start value
head, body = s[a:b].split('always @(posedge clk_sys) begin : rst_block', 1)
body = re.sub(r'(?m)^(\t+reg\b[^=;]*?) *= *(?:0|\d+\'d0);', r'\1;', body)
open(sys.argv[2], 'w').write('''// cut from X68000.sv by run.sh
module mounts(input clk_sys, input RESET, input [1:0] buttons, input [127:0] status, input ioctl_download,
	input [7:0] img_mounted, input [63:0] img_size, input [1:0] fdeject,
	output rst, output [7:0] mounted, output [255:0] slotsize);
''' + head + 'always @(posedge clk_sys) begin : rst_block' + body + '''
assign rst = reset;
assign mounted = img_mounted_d | post_reset_mount;
assign slotsize = ''' + re.search(r'\.mist_slotsize\((\{.*?\})\)', s, re.S).group(1) + ''';
endmodule
''')
PY
G="--std=08 -frelaxed -fsynopsys -Wno-hide -Wno-shared -Wno-binding"
DEPS="$HERE/../diskemu/sim_altram.vhd $R/FDC/FDC_timing.vhd $R/LIB/CRCGENN.vhd $R/LIB/signext.vhd \
	$R/LIB/sftgen.vhd $R/FDC/fmmod.vhd $R/FDC/mfmmod.vhd $R/FDC/fmdem.vhd $R/FDC/mfmdem.vhd \
	$R/diskemu/wrotecont.vhd $R/diskemu/sramcont.vhd $R/diskemu/sasidev.vhd \
	$R/diskemu/tracktable.vhd $R/diskemu/mkgapsync.vhd $R/diskemu/FDemu.vhd $R/diskemu/diskemu.vhd"
fail=0
one() {	# one SLOTSIZE
	W=$B/$1; mkdir -p "$W"; cd "$W"
	ghdl -a $G $DEPS
	ghdl synth $G -gLEAN=1 -gSCSI0=1 -gSLOTSIZE=$1 --out=verilog diskemu > d0.v 2> d88.log || { tail -20 d88.log; return 1; }
	python3 "$HERE/../x68030_scsi/ghdl_dupnames.py" d0.v d88.v > dup.log
	# the XDF circuit alone: its floppy controller is left out (blackboxes)
	ghdl -a $G "$R/diskemu_xdf/diskemu_misterFDC.vhd"
	ghdl synth $G -gSCSI0=1 -gSLOTSIZE=$1 --out=verilog diskemu_misterFDC > x0.v 2> xdf.log || { tail -20 xdf.log; return 1; }
	python3 "$HERE/../x68030_scsi/ghdl_dupnames.py" x0.v x1.v >> dup.log
	# modules that both files hold: keep diskemu's
	python3 - x1.v d88.v xdf.v <<'PY'
import re, sys
have = set(re.findall(r'(?m)^module\s+(\w+)', open(sys.argv[2]).read()))
open(sys.argv[3], 'w').write(re.sub(r'(?ms)^module\s+(\w+).*?^endmodule\n?',
	lambda m: '' if m.group(1) in have else m.group(0), open(sys.argv[1]).read()))
PY
	# a net that GHDL gave the name of the signal it copies it to
	sed -i -E 's/^ *assign (\w+) = \1;.*$//' xdf.v
	# blackboxes: modules nobody has, with every port an input, so that what
	# they would drive stays 0
	python3 - d88.v xdf.v > stubs.v <<'PY'
import re, sys
t = ''.join(open(f).read() for f in sys.argv[1:])
have = set(re.findall(r'(?m)^module\s+(\w+)', t))
seen = {}
for m in re.finditer(r'(?ms)^\s+(\w+)\s+(#\(.*?\)\s*)?(\w+)\s*\(\s*(\.\w+\(.*?)\);', t):
    if m.group(1) not in have:
        ps, pp = seen.setdefault(m.group(1), (set(), set()))
        ps.update(re.findall(r'\.(\w+)\(', m.group(4))); pp.update(re.findall(r'\.(\w+)\(', m.group(2) or ''))
for n, (ps, pp) in seen.items():
    print('module %s %s(%s);\nendmodule' % (n, '#(parameter %s) ' % ', '.join(p + '=0' for p in sorted(pp)) if pp else '', ', '.join('input [31:0] ' + p for p in sorted(ps))))
PY
	verilator --binary --timing -j 4 -CFLAGS -O0 +1364-2005ext+v -Wno-fatal -Wno-lint -Wno-style -Wno-WIDTH -Wno-MULTIDRIVEN \
		-GSLOT=$1 --top-module tb --Mdir obj -o tb "$HERE/tb.sv" "$B/mounts.sv" d88.v xdf.v stubs.v > build.log 2>&1 \
		|| { grep "%Error" build.log | head -20; return 1; }
	obj/tb > run.log 2>&1 || true
}
(one 0) & (one 1) & wait
for s in 0 1; do echo "== SLOTSIZE $s"; cat "$B/$s/run.log"; done
grep -q "ALL RIGHT$" "$B/1/run.log" || fail=1
grep -q "WRONG" "$B/0/run.log" || { echo "SLOTSIZE 0 shows no wrong size: the bench is blind"; fail=1; }
[ $fail = 0 ] && echo PASS || { echo FAIL; exit 1; }
