# jt51 for the X68030 build

A copy of `rtl/sound/jt51` (Jose Tejada's YM2151, GPL-3.0) with the ten area
patches of the MillieX68000 Analogue Pocket port (uniplexed/milliex68000,
`rtl/jt51/patches`, GPL-3.0-or-later), applied in this order:

p01 p02 p03 p04 p05 p06 p08 p09 p10 p11

(`patches/` holds them; p07 is left out upstream too). They keep the outputs
the same on every clock: `sim/jt51/run.sh` runs this copy in lockstep with
`rtl/sound/jt51` and compares dout, ct1, ct2, irq_n and both sample outputs.
The Pocket port measured the patched jt51 at 767 ALMs against 1,084, with 3
more M10K (the phinc, sine and exp tables) and 2 DSP blocks.

Only `X68030.qsf` (through `files030.qip`) uses this copy; the X68000 build
keeps `rtl/sound/jt51`.

To rebuild it from the original:

    cp rtl/sound/jt51/*.v rtl/sound/jt51_030/
    cd rtl/sound/jt51_030
    for p in p01 p02 p03 p04 p05 p06 p08 p09 p10 p11; do patch -p1 -i patches/$p*.patch; done
