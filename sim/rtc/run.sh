#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# rp5c15 lockstep, from the MillieX68000 Pocket port (sim/rtc): the X68030
# build's rtl/rtc/rp5c15_030.vhd against rtl/rtc/rp5c15.vhd, for a clock that
# divides into 16 Hz and one that does not. Needs GHDL. Prints PASS or FAIL.
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
W=${SIMDIR:-/tmp/x68030_sim_rtc}
G="--std=08 -frelaxed -fsynopsys"
rm -rf "$W"; mkdir -p "$W"; cd "$W" || exit 1
ghdl -a $G --work=up "$ROOT/rtl/rtc/rtcbody.vhd" "$ROOT/rtl/rtc/rp5c15.vhd" > analyse.out 2>&1 || { cat analyse.out; echo FAIL; exit 1; }
ghdl -a $G "$ROOT/rtl/rtc/rtcbody.vhd" "$ROOT/rtl/rtc/rp5c15_030.vhd" "$ROOT/sim/rtc/tb_rp5c15_lockstep.vhd" \
    >> analyse.out 2>&1 || { cat analyse.out; echo FAIL; exit 1; }
ghdl -e $G tb_rp5c15_lockstep >> analyse.out 2>&1 || { cat analyse.out; echo FAIL; exit 1; }
rc=0
for F in 10000 10007; do
    for SEED in 1 2; do
        ghdl -r $G tb_rp5c15_lockstep -gCLKFREQ=$F -gSEED=$SEED > sim_${F}_$SEED.out 2>&1 || rc=1
        echo "clkfreq $F seed $SEED: $(grep -o 'checks [0-9]* mismatches [0-9]*' sim_${F}_$SEED.out)"
        grep -q "checks [1-9][0-9]* mismatches 0" sim_${F}_$SEED.out || rc=1
    done
done
[ $rc = 0 ] && echo PASS || echo FAIL
exit $rc
