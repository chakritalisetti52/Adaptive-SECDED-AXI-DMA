# vivado -mode batch -source scripts/synth_ooc.tcl -tclargs PART ?MODE? ?ECC? ?OVERLAP?
if {$argc<1} {error "Specify actual FPGA part, e.g. -tclargs xc7a35tcpg236-1 2 1 1"}
set part [lindex $argv 0]
set mode 2;set ecc 1;set overlap 1
if {$argc>1} {set mode [lindex $argv 1]}
if {$argc>2} {set ecc [lindex $argv 2]}
if {$argc>3} {set overlap [lindex $argv 3]}
set root [file normalize [file join [file dirname [info script]] ..]]
set out [file join $root results synth_${part}_m${mode}_e${ecc}_o${overlap}]
file mkdir $out
read_verilog -sv [glob [file join $root rtl *.sv]]
read_xdc [file join $root constraints clock_ooc.xdc]
synth_design -top dma_final_top -part $part -mode out_of_context -generic [list SCHED_MODE=$mode ECC_ENABLE=$ecc OVERLAP_ENABLE=$overlap FAULT_INJECT_ENABLE=0]
report_utilization -file [file join $out utilization.rpt]
report_timing_summary -file [file join $out timing_synthesis.rpt]
check_timing -verbose -file [file join $out timing_checks.rpt]
write_checkpoint -force [file join $out dma_final_synth.dcp]
puts "OOC synthesis only; not routed timing, board IO timing, or a bitstream."
