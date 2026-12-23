# X68030.qsf for X68030MMU.qsf, without its set_hps_location_assignment lines:
# Quartus takes that command only in the project's own .qsf, not in a file it
# sources, and sys/sys.tcl assigns the same HPS pins
set x030_f [open X68030.qsf r]
set x030_t [read $x030_f]
close $x030_f
eval [regsub -all -line {^set_hps_location_assignment .*$} $x030_t {}]
