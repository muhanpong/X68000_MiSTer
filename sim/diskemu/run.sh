#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# SASI/SxSI/SRAM lockstep of rtl/diskemu/diskemu.vhd, LEAN 0 against LEAN 1
# (the X68030 build's setting), on the MillieX68000 Pocket port's scenarios
# (sim/fdd/run_sasi.sh there): every output X68K_top connects compared every
# clock, plus the bytes the host and the images see. Needs GHDL.
# usage: run.sh [scenario ...] (default: sasi_read sasi_write sxsi_rw sram_ls)
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
W=${SIMDIR:-/tmp/x68030_sim_diskemu}
G="--std=08 -frelaxed -fsynopsys -Wno-hide -Wno-shared -Wno-binding"
R=$ROOT/rtl
DEPS="$ROOT/sim/diskemu/sim_altram.vhd $R/FDC/FDC_timing.vhd $R/LIB/CRCGENN.vhd $R/LIB/signext.vhd $R/LIB/sftgen.vhd \
    $R/FDC/fmmod.vhd $R/FDC/mfmmod.vhd $R/FDC/fmdem.vhd $R/FDC/mfmdem.vhd \
    $R/diskemu/wrotecont.vhd $R/diskemu/sramcont.vhd $R/diskemu/sasidev.vhd \
    $R/diskemu/tracktable.vhd $R/diskemu/mkgapsync.vhd $R/diskemu/FDemu.vhd $R/diskemu/diskemu.vhd"
rm -rf "$W"; mkdir -p "$W"; cd "$W" || exit 1
ghdl -a $G --work=pocket $DEPS > analyse.out 2>&1 || { tail -20 analyse.out; echo FAIL; exit 1; }
ghdl -a $G $DEPS "$ROOT/sim/diskemu/tb_sasi.vhd" >> analyse.out 2>&1 || { tail -20 analyse.out; echo FAIL; exit 1; }
ghdl -e $G tb_sasi >> analyse.out 2>&1 || { tail -20 analyse.out; echo FAIL; exit 1; }
[ $# -ge 1 ] || set -- sasi_read sasi_write sxsi_rw sram_ls
rc=0
for SCEN in "$@"; do
    OUT=$(ghdl -r $G tb_sasi -gSCEN="$SCEN" --ieee-asserts=disable 2>&1)
    echo "$OUT" > "$SCEN.out"
    echo "$SCEN: $(echo "$OUT" | grep -E '^(checks|PASS|FAIL)' | tr '\n' ' ')"
    echo "$OUT" | grep -q '^PASS' && ! echo "$OUT" | grep -q '^FAIL' || rc=1
done
[ $rc = 0 ] && echo PASS || echo FAIL
exit $rc
