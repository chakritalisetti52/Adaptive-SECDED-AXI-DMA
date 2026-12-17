# Validation record and remaining hardware work

## Executed here

All RTL/tests are source-delivered. The Verilator runner treats default warnings
as errors, enables assertions and timing simulation, and requires a PASS marker.
No FPGA resource, timing or power numbers are invented.

| Suite | Coverage / observed result |
|---|---|
| Core lint | Passed for final top with default parameters |
| ECC unit | 21,032 clean/single/double checks passed |
| Main integration | 65 completions per run, three scheduler modes × five stall seeds |
| Feature controls | 65 each for sequential and ECC-disabled variants |
| Parameters | 65 each for queue=3/FIFO=8 and queue=1/FIFO=24 |
| End-to-end faults | 5,259 completions each for sequential and overlap, seed 7 |
| Performance | 448 completions across four ECC/overlap combinations |
| Epoch collision | New-period debit plus 24/24/16-byte splitting passed |
| Board RTL demo | Four switch configurations passed; destination RAM checked |
| Tcl scripts | Structural completeness checked; Vivado execution not available |

The main suite checks tagged acceptance/completion, queue backpressure, pointer
wrap, source snapshots and destination data, no stale FIFO at context switch,
4 KiB limits, AR/AW/W stability under stalls, beat counts, latency decomposition,
invalid requests with no AXI, middle-beat RRESP and BRESP faults, partial confirmed
progress, combined system reset during traffic and subsequent recovery. Overlap
coverage records write-address acceptance before the current read burst ends.

Fault tests cover every single-bit position and every double-bit pair in a
72-bit codeword, cycling target beat positions. Every such test is followed by
a clean descriptor. They verify cause bits/counts, corrupt-word write suppression,
W stability under stalls, accumulated correction counts across a preempted context,
and simultaneous ECC + RRESP + BRESP causes. They do not model radiation rates,
physical FPGA upsets, ECC protection of control state, or arbitrary multi-bit faults.

The self-checking testbenches validate data; CSV summary scripts do not substitute
for those checks. Paired sweep checks also assert exact fast-path cycle savings
and equal ECC-on/off functional cycle counts. Equal cycles do not imply equal
critical-path delay or area.

## Tool/environment provenance

The authoring environment used the Python `verilator` wheel version 5.48.0,
GNU C++/make and Python. Its launcher identifies as
`rev vUNKNOWN-built20260516-4e853d8`; generated simulator summaries identify as
`Verilator 5.49`. That naming discrepancy is recorded rather than silently calling
it an official 5.49 release. See `results/tool_versions.txt` and the build logs.
`--output-split 0` avoids a missing precompiled-header include flag in this wheel.

## Not yet executed

1. Run the supplied XSIM suite on your installed Vivado; preserve its own logs.
2. Run out-of-context synthesis for the comparison configurations. Record LUT,
   FF, BRAM and timing information. The asynchronous-read ECC FIFO may map to
   registers/LUT RAM; the demo RAM is written for synchronous block-RAM inference.
3. For Basys 3, run the supplied implementation flow. Review all timing/DRC/CDC
   reports, inferred memories and unconstrained paths. If timing does not close,
   optimize/pipeline the identified path and rerun tests before claiming 100 MHz.
4. Program the locally generated bitstream, test all switch modes, and capture
   completion/error/latency signals with ILA if needed.
5. If reporting power, generate activity and use a documented power-analysis flow;
   no power measurement is included here.

## Scope limits

No PCIe/DDR integration, operating-system driver, AXI-Lite configuration bank,
scatter-gather descriptor memory fetch, unaligned transfers, memmove semantics,
multiple outstanding IDs, formal proof, AXI VIP certification, hardware timeout/
isolation, full AXI-REALM reproduction or generalized real-time guarantee is
claimed. Malformed early/late RLAST recovery logic is present but is not covered
by the reported campaign. A permanently unresponsive slave requires external
system recovery. Reset only after quiescence or together with the endpoint.

This is the final combined **RTL implementation package**, with completed
simulation evidence within the documented scope. Hardware validation is a
separate remaining milestone, not something a supplied source ZIP can certify.
