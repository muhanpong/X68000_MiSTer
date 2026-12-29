derive_pll_clocks
derive_clock_uncertainty;

set_clock_groups -asynchronous \
    -group [get_clocks {*|video_clock|pll_inst|*|divclk}] \
    -group [get_clocks {*|pll|pll_inst|*|divclk}] \
    -group [get_clocks {pll_hdmi|*|divclk}] \
    -group [get_clocks {pll_audio|*|divclk}] \
    -group [get_clocks {*|h2f_user0_clk}] \
    -group [get_clocks {spi_sck}] \
    -group [get_clocks {hdmi_sck}] \
    -group [get_clocks {FPGA_CLK1_50}] \
    -group [get_clocks {FPGA_CLK2_50}] \
    -group [get_clocks {FPGA_CLK3_50}]


set_multicycle_path -from [get_clocks { *|pll|pll_inst|altera_pll_i|*[0].*|divclk}] -to [get_clocks { *|pll|pll_inst|altera_pll_i|*[1].*|divclk}] -start -setup 2
set_multicycle_path -from [get_clocks { *|pll|pll_inst|altera_pll_i|*[0].*|divclk}] -to [get_clocks { *|pll|pll_inst|altera_pll_i|*[1].*|divclk}] -start -hold 1
set_multicycle_path -from [get_clocks { *|pll|pll_inst|altera_pll_i|*[1].*|divclk}] -to [get_clocks { *|pll|pll_inst|altera_pll_i|*[0].*|divclk}] -end -setup 2
set_multicycle_path -from [get_clocks { *|pll|pll_inst|altera_pll_i|*[1].*|divclk}] -to [get_clocks { *|pll|pll_inst|altera_pll_i|*[0].*|divclk}] -end -hold 1

set_multicycle_path -from {emu:emu|X68K_top:X68K_top|DMA63450:DMA|*} -setup 2
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|DMA63450:DMA|*} -hold 1

# fx68k (X68K_top's G68000 generate); in the X68030 build this matches nothing
set_multicycle_path -from {emu|X68K_top|*G68000:MPU|*} -setup 2
set_multicycle_path -from {emu|X68K_top|*G68000:MPU|*} -hold 1
set_multicycle_path -to   {emu|X68K_top|*G68000:MPU|*} -setup 2
set_multicycle_path -to   {emu|X68K_top|*G68000:MPU|*} -hold 1

set_false_path -from {emu:emu|X68K_top:X68K_top|contcont:cont|contval*}
#port-B is read-only
set_false_path -from {*~portb_we_reg} -to {*VLBUF*}
set_false_path -from {*~PORT_B_WRITE_ENABLE_REG} -to {*VLBUF*}
# So is the graphic palette RAMs': grpal.vhd ties every gpram's wren_b to '0',
# and no path from its write enable register is real.
set_false_path -from {*grpal:gpal|gpram:*~portb_we_reg}
# CACHEMEMWN (rtl/cycV) is a simple dual-port RAM: port A writes, port B only
# reads (the entity has no port B write).
set_false_path -from {*|CACHEMEMWN:*|*~PORT_B_WRITE_ENABLE_REG}

set_multicycle_path -to {emu:emu|X68K_top:X68K_top|sprram:spmem|bgvram:*} -setup 2
set_multicycle_path -to {emu:emu|X68K_top:X68K_top|sprram:spmem|bgvram:*} -hold 1

set_multicycle_path -from {emu:emu|X68K_top:X68K_top|vidcont:vc|vaddr*} -to {emu:emu|X68K_top:X68K_top|memcont:RAM|cachecont:CACHEC|*} -end -setup 2
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|vidcont:vc|vaddr*} -to {emu:emu|X68K_top:X68K_top|memcont:RAM|cachecont:CACHEC|*} -end -hold 1

# vaddr has two clocks into the registers that take the screen's requests:
# vreqsync's (the graphic planes, for cachecont and gvram_ctrl) and tvram_ddr's
# t*_first and t*_good. They pass a request on only when it was the same at two
# edges, so what the memory controllers' state machines see comes from
# registers and has the usual one clock.
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|vidcont:vc|vaddr*} -to {emu:emu|X68K_top:X68K_top|vreqsync:*|*} -end -setup 2
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|vidcont:vc|vaddr*} -to {emu:emu|X68K_top:X68K_top|vreqsync:*|*} -end -hold 1
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|vidcont:vc|vaddr*} -to {emu:emu|X68K_top:X68K_top|tvram_ddr:TVRAM_DDR_I|t?_first*} -end -setup 2
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|vidcont:vc|vaddr*} -to {emu:emu|X68K_top:X68K_top|tvram_ddr:TVRAM_DDR_I|t?_first*} -end -hold 1
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|vidcont:vc|vaddr*} -to {emu:emu|X68K_top:X68K_top|tvram_ddr:TVRAM_DDR_I|t?_good*} -end -setup 2
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|vidcont:vc|vaddr*} -to {emu:emu|X68K_top:X68K_top|tvram_ddr:TVRAM_DDR_I|t?_good*} -end -hold 1


# YM3802 interpolator clock-enable paths
# em3802 advances once every four 40 MHz clock cycles.
set_multicycle_path -end -setup 4 -to [get_registers {*|em3802:midi|interp_spacing[*] *|em3802:midi|interp_countdown[*]}]
set_multicycle_path -end -hold 3 -to [get_registers {*|em3802:midi|interp_spacing[*] *|em3802:midi|interp_countdown[*]}]
