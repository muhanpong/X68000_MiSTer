#!/bin/sh
# Builds and runs the x68030_cpu testbench at every processor speed, with
# the AP68030's coprocessor interface left out (COPRO 0, the X68030 build)
# and in (COPRO 1), and with main RAM through the native port (FAST 1, the
# X68030 build) and through the X68000 bus (FAST 0): the program must pass
# the same way in each.  CONFIGS="c:f ..." picks them, DEFS adds defines.
# Needs verilator 5.x, ghdl (with synth), m68k-linux-gnu binutils, python3.
set -e
cd "$(dirname "$0")"
RTL=../../rtl
AP=$RTL/AP68030
mkdir -p build

# the core's interrupt controller, VHDL to Verilog
ghdl -a --std=08 -fsynopsys --workdir=build $RTL/INTcont.vhd
ghdl synth --std=08 -fsynopsys --workdir=build --out=verilog intcont > build/intcont.v

# the test program
m68k-linux-gnu-as -m68030 -m68881 -o build/prog.o prog.S
m68k-linux-gnu-ld -Ttext=0 -e 0 -o build/prog.elf build/prog.o
m68k-linux-gnu-objcopy -O binary build/prog.elf build/prog.bin
python3 -c "
import sys
d = open('build/prog.bin','rb').read()
if len(d) % 2: d += b'\0'
open('build/prog.hex','w').write('\n'.join('%04x' % (d[i]<<8|d[i+1]) for i in range(0,len(d),2))+'\n')"

fail=0
# configurations COPRO:FAST; the X68030 build is 0:1
for cf in ${CONFIGS:-0:1 0:0 1:1}; do
c=${cf%%:*}; f=${cf##*:}
verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style -Wno-WIDTH -Wno-TIMESCALEMOD \
  -Wno-CASEINCOMPLETE --output-split 20000 --output-split-cfuncs 500 -CFLAGS -O1 \
  -I$AP -I$AP/core --top-module tb -GCOPRO=$c -GFAST=$f $DEFS --Mdir build/obj$c$f -o tb_x68030 \
  tb.sv $RTL/x68030/x68030_cpu.v build/intcont.v \
  $AP/ap030_top.v $AP/ap030_core.v $AP/ap030_memsys.v $AP/ap030_mmu.v $AP/ap030_mmu_ec.v $AP/ap030_cache.v \
  $AP/ap030_bus.v $AP/ap030_alu.v $AP/ap030_muldiv.v $AP/ap030_regfile.v \
  > build/build$c$f.log 2>&1 || { grep -E "^%Error" build/build$c$f.log | head -20; exit 1; }

for s in ${SPEEDS:-0 1 2 3}; do
	echo "== COPRO $c, FAST $f, speed $s"
	build/obj$c$f/tb_x68030 +speed=$s "$@" | tee build/run_${c}${f}_$s.log
	grep -q "^PASS" build/run_${c}${f}_$s.log || fail=1
done
done
[ $fail = 0 ] && echo "ALL PASS" || { echo "FAILURES"; exit 1; }
