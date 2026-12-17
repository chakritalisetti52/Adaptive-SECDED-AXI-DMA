# Vivado GUI Tcl console: source {C:/DMA_FINAL/scripts/create_vivado_project.tcl}
set root [file normalize [file join [file dirname [info script]] ..]]
if {![info exists dma_part]} {set dma_part xc7a35tcpg236-1}
create_project -force DMA_FINAL [file join $root vivado_project] -part $dma_part
add_files [glob [file join $root rtl *.sv]]
add_files [glob [file join $root demo *.sv]]
add_files -fileset sim_1 [glob [file join $root tb *.sv]]
set_property top dma_final_top [get_filesets sources_1]
set_property top dma_final_tb [get_filesets sim_1]
set_property generic {SCHED_MODE=2 OVERLAP_ENABLE=1 ECC_ENABLE=1} [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "Ready for launch_simulation. Expected: FINAL PASS mode=2 checked_completions=65"
puts "The selected part is a simulation default. Use build_basys3.tcl only for a Basys 3."
