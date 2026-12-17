set root [file normalize [file join [file dirname [info script]] ../..]]
cd [file dirname [file normalize [info script]]]
proc checked_exec {command {marker ""}} {
    if {[catch {exec {*}$command 2>@1} output]} {puts $output; error "Tool failed"}
    puts $output
    if {$marker ne "" && [string first $marker $output]<0} {error "Missing $marker"}
    if {[regexp {FATAL|FAIL:|Assertion failed} $output]} {error "Simulator failure"}
}
set sources [concat [glob [file join $root rtl *.sv]] [glob [file join $root demo *.sv]] [glob [file join $root tb *.sv]]]
checked_exec [list xvlog -sv {*}$sources]
foreach overlap {0 1} {
    checked_exec [list xelab dma_fault_tb -debug typical -s faults$overlap -generic_top OVERLAP_ENABLE=$overlap]
    checked_exec [list xsim faults$overlap -runall -testplusarg seed=7 -testplusarg csv=faults$overlap.csv -log faults$overlap.log] "DMA_FAULT PASS overlap=$overlap fault_cases=2628 checked_completions=5259"
}
puts "BOTH FAULT CONFIGURATIONS PASS"
