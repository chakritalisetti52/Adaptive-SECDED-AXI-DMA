# Run from a Vivado-enabled command prompt:
# vivado -mode batch -source scripts/run_xsim.tcl
set root [file normalize [file join [file dirname [info script]] ..]]
set out [file join $root results xsim]
file mkdir $out
cd $out
proc run_tool {command {expected ""}} {
    if {[catch {exec {*}$command 2>@1} output]} {puts $output;error "Command failed: $command"}
    puts $output
    if {$expected ne "" && [string first $expected $output]<0} {error "Missing PASS marker: $expected"}
    if {[regexp {%Error|FAIL:|FATAL|Fatal:|Assertion failed} $output]} {error "Failure in simulator output"}
}
proc simulate {top snap generics expected {seed 1}} {
    set command [list xelab $top -debug typical -s $snap]
    foreach generic $generics {lappend command -generic_top $generic}
    run_tool $command
    run_tool [list xsim $snap -runall -testplusarg seed=$seed -testplusarg csv=${snap}.csv -log ${snap}.log] $expected
}
set sources [concat [glob [file join $root rtl *.sv]] [glob [file join $root demo *.sv]] [glob [file join $root tb *.sv]]]
run_tool [list xvlog -sv {*}$sources]
simulate secded_64_tb ecc_unit {} {SECDED PASS checks=21032}
simulate budget_epoch_tb epoch {} {BUDGET_EPOCH PASS}
simulate dma_demo_tb demo {} {DEMO_ALL PASS modes=4}
for {set mode 0} {$mode<3} {incr mode} {
    set snap mode$mode
    run_tool [list xelab dma_final_tb -generic_top SCHED_MODE=$mode -debug typical -s $snap]
    for {set seed 1} {$seed<=5} {incr seed} {
        run_tool [list xsim $snap -runall -testplusarg seed=$seed -testplusarg csv=${snap}_seed${seed}.csv -log ${snap}_seed${seed}.log] "FINAL PASS mode=$mode checked_completions=65"
    }
}
foreach spec {{sequential OVERLAP_ENABLE=0} {ecc_off ECC_ENABLE=0} {q3_fifo8 QUEUE_DEPTH=3 FIFO_DEPTH=8} {q1_fifo24 QUEUE_DEPTH=1 FIFO_DEPTH=24}} {
    simulate dma_final_tb [lindex $spec 0] [lrange $spec 1 end] {checked_completions=65}
}
foreach overlap {0 1} {
    simulate dma_fault_tb faults$overlap [list OVERLAP_ENABLE=$overlap] {DMA_FAULT PASS} 7
    foreach ecc {0 1} {
        simulate dma_sweep_tb sweep_o${overlap}_e${ecc} [list OVERLAP_ENABLE=$overlap ECC_ENABLE=$ecc] {checked_completions=112}
    }
}
puts "ALL XSIM REGRESSIONS PASS. These are local Vivado results, separate from supplied Verilator results."
