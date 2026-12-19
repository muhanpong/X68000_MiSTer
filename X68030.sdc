# X68030 build: read after X68000.sdc (X68030.qsf names both).

# The graphic palette RAMs' port B is read-only: grpal.vhd ties every gpram's
# wren_b to '0'. As X68000.sdc does for VLBUF, no path from its write enable
# register is real.
set_false_path -from {*grpal:gpal|gpram:*~portb_we_reg}
