# Measured simulation results

Generated from CSVs by `scripts/summarize_results.py`. Clock period: 10 ns.
These are behavioral Verilator results, not measured FPGA timing or throughput.
The memory model inserts a bubble between read beats; randomized stalls are
used in the stress portions. All comparison modes use the same worker and memory.

## Scheduler tradeoffs (cycles, seed 1)

| Workload | Run to completion (0) | Burst priority (1) | Budgeted priority (2) |
|---|---:|---:|---:|
| Urgent 32 B during normal 4 KiB | 1290 | 50 | 50 |
| Normal 256 B during high flood | 80 | 368 | 128 |
| Normal 4 KiB with urgent arrival | 1280 | 1296 | 7757 |

The urgent result is specific to this arrival pattern. Budgets restrict payload
dispatch per epoch, not wall-clock latency. The 128/256-byte budgets with a
512-cycle period deliberately limit throughput. Mode 2 helps the normal class
in the tested finite priority flood, but a positive normal budget does not by
itself prove starvation freedom for all parameter choices and arrival patterns.

## Isolated small packets

ECC and overlap enabled, load 0, idle fast path enabled, scheduler mode 1
(no budget throttling). End-to-end descriptor acceptance-to-completion latency.

| Payload bytes | Cycles | Latency ns | Effective payload Gbit/s |
|---:|---:|---:|---:|
| 8 | 11 | 110 | 0.582 |
| 16 | 12 | 120 | 1.067 |
| 24 | 13 | 130 | 1.477 |
| 32 | 15 | 150 | 1.707 |
| 40 | 17 | 170 | 1.882 |
| 48 | 19 | 190 | 2.021 |
| 56 | 21 | 210 | 2.133 |

Effective payload throughput = 8 × payload bytes / (cycles × 10 ns). It excludes
reset/test setup and is not sustained PCIe/DDR throughput. See the complete
448-row `performance_sweep.csv` for loads 0–3, fast path on/off, ECC on/off,
overlap on/off, and sizes 8–64, 72, 128, 256, 512, 1024 and 4096 bytes.

The fast path removes exactly one real selection cycle for eligible idle packets
up to 64 bytes; it provides no bypass above 64 bytes. ECC adds no cycle in this
combinational codec implementation. That does **not** mean zero area, power or
critical-path cost: Vivado synthesis and routed timing are still required.

## Verification counts

- ECC unit: 21,032 checks = 8 clean + 576 single-bit + 20,448 double-bit cases.
- Scheduler/control/parameter suite: 19 runs × 65 = 1,235 tagged completions.
- End-to-end ECC campaigns: 2 modes × 5,259 = 10,518 tagged completions.
  Each mode covers all 72 single-bit positions and all 2,556 double-bit pairs,
  each followed by a clean transfer, plus context-count and combined-fault cases.
- Packet/load/feature sweep: 4 configurations × 112 = 448 tagged completions.
- Optional board self-test: 4 switch settings, 2 descriptors each, RAM verified.
- Budget epoch collision: 24/24/16-byte fragments with a refill/dispatch collision.

The fault campaign varies target beat by bit position/pair; it does not exhaust
every pair at every beat or every memory pattern. Triple and larger faults are
outside SEC-DED's guarantee. Fault injection is after encoding, before buffering.

No Vivado/XSIM, synthesis, placement/routing, power analysis, or physical board
run was available in the authoring environment. Supplied Tcl flows remain to
be executed locally; their PASS markers are not part of these measured results.
