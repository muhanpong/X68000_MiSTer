#!/bin/sh
# Builds and runs the x68030_cpu testbench at every processor speed, with
# the AP68030's coprocessor interface left out (COPRO 0, the X68030 build)
# and in (COPRO 1), and with main RAM through the native port (FAST 1, the
# X68030 build) and through the X68000 bus (FAST 0): the program must pass
# the same way in each, and with the second-level cache in that path (1 as the
# third number).  CONFIGS="c:f:l ..." picks them; a fourth
# number 1 adds the memory above 16 MB (and makes the second-level cache 128 KB,
# as in the X68030MMU build) with xmem.S, its test, and
# stress.S, random loads and stores there and in main RAM, DEFS adds defines.
# A fifth number 1 is the X68030 build: the second-level cache that l2_en puts in
# and out, run without it (as many clocks as 0:1:0), with it, and with l2_en
# changing at random moments; stress.S there with both its areas in main RAM.
# MMU=1 run.sh: the processor with its MMU (the X68030MMU build), without the
# coprocessor interface: prog.S less its check that there is no MMU, then
# mmu.S, which translates, faults and restarts as NetBSD's kernel does.
# Needs verilator 5.x, ghdl (with synth), m68k-linux-gnu binutils, python3.
set -e
cd "$(dirname "$0")"
RTL=../../rtl
AP=$RTL/AP68030
mkdir -p build
MMU=${MMU:-0}
if [ $MMU = 1 ]; then PROGS="prog mmu"; ALLCF="0:1:1:1 0:1:1 0:1:0 0:0:0"; SYM="--defsym MMU=1"; else PROGS=prog; ALLCF="0:1:0 0:1:0:0:1 0:1:1 0:0:0 1:1:0"; SYM=; fi

# the core's interrupt controller, VHDL to Verilog
ghdl -a --std=08 -fsynopsys --workdir=build $RTL/INTcont.vhd
ghdl synth --std=08 -fsynopsys --workdir=build --out=verilog intcont > build/intcont.v

# the test programs
[ $MMU = 1 ] && ASM="$PROGS xmem stress" || { ASM="$PROGS stress"; SYM="--defsym MAIN=1"; }
for p in $ASM; do
m68k-linux-gnu-as -m68030 -m68881 -m68851 $SYM -o build/$p$MMU.o $p.S
m68k-linux-gnu-ld -Ttext=0 -e 0 -o build/$p$MMU.elf build/$p$MMU.o
m68k-linux-gnu-objcopy -O binary build/$p$MMU.elf build/$p$MMU.bin
python3 -c "
import sys
d = open('build/$p$MMU.bin','rb').read()
if len(d) % 2: d += b'\0'
open('build/$p$MMU.hex','w').write('\n'.join('%04x' % (d[i]<<8|d[i+1]) for i in range(0,len(d),2))+'\n')"
done

fail=0
# configurations COPRO:FAST:L2; the X68030 build is 0:1:0, X68030MMU 0:1:1:1
for cf in ${CONFIGS:-$ALLCF}; do
IFS=: read c f l x o <<E
$cf
E
x=${x:-0}; o=${o:-0}; P=$PROGS; b=9; [ $x = 1 ] && P="$PROGS xmem stress" && b=12; [ $o = 1 ] && P="$PROGS stress"
verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style -Wno-WIDTH -Wno-TIMESCALEMOD \
  -Wno-CASEINCOMPLETE --output-split 20000 --output-split-cfuncs 500 -CFLAGS -O1 \
  -I$AP -I$AP/core --top-module tb -GMMU=$MMU -GCOPRO=$c -GFAST=$f -GL2=$l -GL2SB=$b -GL2OPT=$o -GXMEM=$x $DEFS --Mdir build/obj$MMU$c$f$l$x$o -o tb_x68030 \
  tb.sv $RTL/x68030/x68030_cpu.v $RTL/x68030/x68030_l2.v $RTL/x68030/x68030_xmem.v build/intcont.v \
  $AP/ap030_top.v $AP/ap030_core.v $AP/ap030_memsys.v $AP/ap030_mmu.v $AP/ap030_mmu_ec.v $AP/ap030_cache.v \
  $AP/ap030_bus.v $AP/ap030_alu.v $AP/ap030_muldiv.v $AP/ap030_regfile.v \
  > build/build$MMU$c$f$l$x$o.log 2>&1 || { grep -E "^%Error" build/build$MMU$c$f$l$x$o.log | head -20; exit 1; }

for s in ${SPEEDS:-0 1 2 3}; do
for p in $P; do
for w in $([ $o = 1 ] && echo 0 1 2 || echo 0); do
	log=build/run_$p${MMU}_$c$f$l$x${o}_$s$w.log
	echo "== $p, MMU $MMU, COPRO $c, FAST $f, L2 $l, XMEM $x, speed $s$([ $o = 1 ] && echo ", switched L2 $w")"
	build/obj$MMU$c$f$l$x$o/tb_x68030 +hex=build/$p$MMU.hex +limit=30000000 +speed=$s +l2sw=$w "$@" | tee $log
	grep -q "^PASS" $log || fail=1
done
done
done
done
# without the cache in the path the switched one must take the same clocks as none
for s in 0 1 2 3; do for p in $PROGS; do
	a=build/run_$p${MMU}_01000_${s}0.log; b=build/run_$p${MMU}_01001_${s}0.log
	[ -f $a ] && [ -f $b ] && { [ "$(grep RESULT $a)" = "$(grep RESULT $b)" ] || { echo "speed $s: $p takes other clocks with the switched cache off"; fail=1; }; }
done; done
[ $fail = 0 ] && echo "ALL PASS" || { echo "FAILURES"; exit 1; }
