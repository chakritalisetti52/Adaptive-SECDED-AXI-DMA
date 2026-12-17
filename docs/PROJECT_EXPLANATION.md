# Overall project and evaluation explanation

## Final idea

The project is a hardware DMA engine that copies data without a CPU moving each
word. It aims to reduce small urgent-transfer delay while protecting temporary
buffer contents and controlling how much traffic each priority class can issue.
The full implementation combines three sources in one datapath and controller.

A descriptor provides source, destination, byte length, priority and an identity
tag. The engine validates it and stores its context. If the engine is idle, a
small urgent descriptor can bypass one selection cycle. Otherwise the scheduler
chooses a queued context when its class has credit. The load hint and boundaries
limit the next burst. Each returned data word is encoded, buffered, decoded and
written. Writes can start before the read burst finishes. At the complete burst
boundary, the scheduler saves progress and may serve another class.

The extra journal-inspired part is not a separate unrelated module: budget
eligibility directly affects which descriptor runs and how large its next job is.
ECC results, confirmed progress and timing stay associated with the original tag
even when the descriptor is paused and resumed.

## Three questions the experiments answer

1. **Does the data arrive correctly?** The testbench snapshots source data at
   descriptor acceptance and compares destination data at successful completion.
   Single faults must be corrected; double faults must produce an error and
   leave the corrupt destination word unchanged. A clean transfer must then work.
2. **Does urgent work wait less?** A 32 B urgent descriptor arrives during a 4 KiB
   normal transfer. Mode 0 completes the active descriptor; modes 1/2 can switch
   at a completed burst. Only this controlled comparison supports the measured gain.
3. **What does protection/scheduling cost?** Sequential/overlap and ECC on/off
   controls use the same interface and workload. Credit limits can reduce normal
   interference but also delay long work. Area and timing cost require Vivado.

## How to explain the main blocks

| Block | Plain-language purpose |
|---|---|
| Two queues | Remember several urgent and normal requests independently |
| Saved context | Resume a partially completed request at the correct addresses |
| Adaptive policy | Shorter bursts at higher externally supplied load levels |
| Budget counter | Limit payload dispatched by each class during a period |
| SEC-DED encoder | Add eight check bits before the word enters the protected buffer |
| SEC-DED decoder | Correct one flipped bit or detect two before writing the word |
| Registered W stage | Keep output stable while the receiving memory stalls |
| Retirement logic | Finish outstanding bus activity before changing contexts |
| Completion record | Tell the caller which request finished and what happened |

## Baselines are controls within this implementation

Mode 0 is a real run-to-completion scheduler with no invented delay. Mode 1
allows burst-boundary priority but has no budgets. Mode 2 adds budgets. These
are fair internal controls using the same worker, not vendor-DMA or paper replicas.
Fast on/off removes exactly one real cycle for eligible idle requests. The
8–56 B packet sweep is included along with larger sizes and all four loads.

## What the final demonstration should show

Start with clean copies and all PASS markers. Show one single-bit correction,
then a detected double-bit error with a clean following transfer. Explain that
SEC-DED cannot correct arbitrary double-bit errors, and a failing burst is not
rolled back. Show the urgent-transfer and priority-flood comparisons, followed
by the slower background case under restrictive budgets. Finally present local
Vivado resource/timing reports and board evidence once you have run them.

Do not describe an assumed 100 MHz simulation clock as achieved FPGA Fmax.
Do not describe a behavioral effective-throughput number as PCIe throughput.
The optional board demo is an internal-memory test of the integrated core.

## Suggested final project evidence

Keep the RTL revision/hash, simulator logs, per-descriptor CSVs, graphs, Vivado
version and selected part, synthesis/routed reports, board photographs/ILA traces,
and a short explanation of unsupported cases. This makes the work reproducible
and gives your evaluator a clear distinction between implementation and evidence.
