# X68030 build: read after X68000.sdc (X68030.qsf names both).

# The graphic palette RAMs' port B is read-only: grpal.vhd ties every gpram's
# wren_b to '0'. As X68000.sdc does for VLBUF, no path from its write enable
# register is real.
set_false_path -from {*grpal:gpal|gpram:*~portb_we_reg}

# CACHEMEMWN (rtl/cycV) is a simple dual-port RAM: port A writes, port B only
# reads (the entity has no port B write). As above, no path from port B's
# write enable register is real.
set_false_path -from {*|CACHEMEMWN:*|*~PORT_B_WRITE_ENABLE_REG}

# The CRTC's field parity is vaddrmod's bit 0 in interlaced modes and reaches
# cachecont through the same logic as vidcont's vaddr, which X68000.sdc gives
# two clocks. Like vaddr it changes only at a line boundary: once per
# interlaced frame, at the end of the frame's last line (mister_sync), a
# clock or more before the frame start event that resets vaddr (two
# synchronizer registers against three).
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|x68k_native_crtc:CRTC|field_sync[1]} -to {emu:emu|X68K_top:X68K_top|memcont:RAM|cachecont:CACHEC|*} -end -setup 2
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|x68k_native_crtc:CRTC|field_sync[1]} -to {emu:emu|X68K_top:X68K_top|vreqsync:*|*} -end -setup 2
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|x68k_native_crtc:CRTC|field_sync[1]} -to {emu:emu|X68K_top:X68K_top|memcont:RAM|cachecont:CACHEC|*} -end -hold 1
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|x68k_native_crtc:CRTC|field_sync[1]} -to {emu:emu|X68K_top:X68K_top|vreqsync:*|*} -end -hold 1

# vidcont's scroll latches (t/g0-g3 _voffset_lat) load only at vpstart and
# hcomp, the clock edges at which vaddr changes, and are added to vaddrmod in
# the next line's address: the same two clocks into cachecont as vaddr.
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|vidcont:vc|*_voffset_lat[*]} -to {emu:emu|X68K_top:X68K_top|memcont:RAM|cachecont:CACHEC|*} -end -setup 2
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|vidcont:vc|*_voffset_lat[*]} -to {emu:emu|X68K_top:X68K_top|vreqsync:*|*} -end -setup 2
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|vidcont:vc|*_voffset_lat[*]} -to {emu:emu|X68K_top:X68K_top|memcont:RAM|cachecont:CACHEC|*} -end -hold 1
set_multicycle_path -from {emu:emu|X68K_top:X68K_top|vidcont:vc|*_voffset_lat[*]} -to {emu:emu|X68K_top:X68K_top|vreqsync:*|*} -end -hold 1

# X68030MMU build: the memory above 16 MB. tvram_ddr's xm_dout (80 MHz) is
# written before xm_done rises, and x68030_xmem (40 MHz) takes it into rdata
# only after it has seen xm_done; the next change needs a new request. It is
# still for at least 37.5 ns before and 112.5 ns after every edge that takes
# it (sim/xmem_port), so no hold time between the two is real. In the other
# builds this matches nothing.
set_false_path -hold -from {*|tvram_ddr:TVRAM_DDR_I|xm_dout[*]} -to {*|x68030_xmem:*|rdata[*]}
