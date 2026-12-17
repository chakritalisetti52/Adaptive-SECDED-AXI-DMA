# Optional Basys 3 ONLY. Builds a self-test with internal RAM; no DDR or PCIe.
# vivado -mode batch -source scripts/build_basys3.tcl
set root [file normalize [file join [file dirname [info script]] ..]]
set out [file join $root results basys3]
file mkdir $out
create_project -force DMA_BASYS3 [file join $root vivado_basys3] -part xc7a35tcpg236-1
add_files [glob [file join $root rtl *.sv]]
add_files [glob [file join $root demo *.sv]]
add_files -fileset constrs_1 [file join $root constraints basys3_demo.xdc]
set_property top dma_basys3_demo [get_filesets sources_1]
update_compile_order -fileset sources_1
launch_runs synth_1 -jobs 2
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {error "Synthesis did not complete"}
launch_runs impl_1 -to_step route_design -jobs 2
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error "Implementation did not complete"}
open_run impl_1
report_utilization -file [file join $out utilization_routed.rpt]
report_timing_summary -report_unconstrained -file [file join $out timing_routed.rpt]
report_drc -file [file join $out drc.rpt]
report_cdc -file [file join $out cdc.rpt]
check_timing -verbose -file [file join $out timing_checks.rpt]
set paths [get_timing_paths -delay_type max -max_paths 1]
if {[llength $paths]==0} {error "No constrained internal timing path found"}
if {[get_property SLACK [lindex $paths 0]]<0} {error "100 MHz setup timing failed; inspect timing_routed.rpt before using hardware"}
set hold_paths [get_timing_paths -delay_type min -max_paths 1]
if {[llength $hold_paths]>0 && [get_property SLACK [lindex $hold_paths 0]]<0} {error "Hold timing failed"}
write_checkpoint -force [file join $out dma_basys3_routed.dcp]
write_bitstream -force [file join $out dma_basys3_demo.bit]
puts "Bitstream built. Inspect DRC/CDC/timing reports, then program via Hardware Manager."
