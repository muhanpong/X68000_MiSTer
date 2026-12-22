# sys/sys.tcl with the X68030 build's file list, sys030.qip, for sys/sys.qip
set sys030_f [open sys/sys.tcl r]
set sys030_t [read $sys030_f]
close $sys030_f
eval [string map {sys/sys.qip rtl/x68030/sys030.qip} $sys030_t]
