# Architecture and interface contract

## Control and data paths

```mermaid
flowchart TD
    D[Descriptor input] --> Q[Two priority queues]
    D --> F[Idle fast-path decision]
    F --> S[Budget scheduler]
    Q --> S
    L[Load-based burst policy] --> S
    S --> J[One bounded burst job]
    J --> R[AXI read channel]
    R --> E[SEC-DED encoder]
    E --> B[Protected FIFO]
    B --> C[SEC-DED decoder]
    C --> W[Registered AXI write stage]
    W --> T[Drain and retire]
    T --> S
    S --> O[Tagged completion and counters]
```

Read and write channel state machines operate concurrently when overlap is
selected. The diagram shows data dependency, not sequential phase scheduling.
There is at most one read burst and one write burst in flight, belonging to one
job. There is no cross-burst double buffering or multiple-outstanding-ID engine.

`dma_final_top` integrates `dma_budget_scheduler`, `dma_burst_worker`,
`adaptive_burst_controller` and `fast_path_controller`. The worker uses
`secded_64_encode`, `secded_64_decode` and `dma_fifo`.

## Scheduler and descriptors

Class 0 is normal; class 1 is high. Each class has its own queue. Active/paused
contexts remain at the queue head and retain source, destination, remaining
length, tag, confirmed progress, timestamps and accumulated ECC counts. Within
one class ordering is FIFO; across classes independent work may be reordered.
PICK chooses a context, ISSUE holds a stable job until accepted, and WAIT_JOB
waits for complete read/write retirement. The FIFO and output stage are empty
before another job is dispatched.

| Parameter | Default | Meaning |
|---|---:|---|
| `QUEUE_DEPTH` | 4 | Entries per class, including the active/paused head |
| `TAG_WIDTH` | 8 | Returned descriptor tag width |
| `FIFO_DEPTH` | 32 | Buffered words; also caps each job's beats |
| `SCHED_MODE` | 2 | 0: descriptor completion; 1: burst priority; 2: budget priority |
| `PERIOD_CYCLES` | 512 | Shared budget renewal period |
| `HIGH_BUDGET_BYTES` | 128 | High-class payload credit per period |
| `NORMAL_BUDGET_BYTES` | 256 | Normal-class payload credit per period |
| `ECC_ENABLE` | 1 | Codec enabled; 0 provides a raw-data comparison control |
| `OVERLAP_ENABLE` | 1 | Write may begin before read completion |
| `FAULT_INJECT_ENABLE` | 0 | Compile-time enable for the experiment fault hook |

A descriptor is accepted at a rising edge with `desc_valid && desc_ready`.
Hold all input descriptor fields while valid and not ready. Ready depends on
the selected class. Tags should uniquely identify outstanding work; uniqueness
is the caller's responsibility. There is no full-queue same-cycle pop/push bypass.

Accepted operations require positive lengths and source/destination/length
multiples of 8 bytes. An address range may end exactly at 2^32 but must not wrap
past it. Invalid requests receive an error completion without issuing AXI.
Copies must be nonoverlapping and independent across reorderable descriptors.
This is not memmove and has no dependency or cache-coherency tracking.

The idle bypass accepts an eligible high-priority descriptor of at most 64 B
and prepares ISSUE on the same edge. Both queues must be empty and budget must
permit progress. It saves one real PICK cycle; there is no artificial setup wait.

## Burst sizing and budgeting

Policy is 16/8/4/2 beats for loads 0/1/2/3, or fixed 8 beats when adaptation is
disabled. `system_load` is an **external hint**, not an internally measured load.
Policy is sampled while preparing each job. The issued size is the minimum of
policy, remaining descriptor words, FIFO depth, source and destination 4 KiB
limits, 256 beats, and available class credit in mode 2.

Budget is reserved at job acceptance, even if that job later fails. It counts
copied payload dispatched, not both read+write traffic, wall-clock occupancy or
acknowledged bytes. Credits reset rather than accumulate; no borrowing occurs.
A refill concurrent with dispatch debits the new epoch. A job authorized in an
old epoch can complete in the next one, so observed bus beats per epoch need not
match dispatch credit. This design does not enforce per-beat interconnect traffic.

Mode 2 selects high first among eligible classes; normal runs if high is absent
or exhausted. Both can idle waiting for refill. The supplied configuration
improves normal progress in the tested finite flood. Arbitrary budgets/periods
are not a proof of starvation freedom, deadline guarantees or worst-case latency.

## SEC-DED protection and faults

Each 64-bit payload is encoded into 72 bits. Hamming positions 1,2,4,8,16,32,64
are parity; remaining positions 1–71 hold data; bit 71 is overall parity. The
buffer stores these 72 bits plus one separate AXI-error poison bit (73 total).
The poison bit, descriptor queues, control state and post-decode stage are not
ECC protected. This protects the encoded buffering region, not the whole system.

| Syndrome | Overall parity | Classification |
|---|---|---|
| Zero | Even | Clean |
| Nonzero, valid position | Odd | Correct that bit |
| Zero | Odd | Correct overall-parity bit |
| Nonzero | Even | Double-bit error detected |

An odd-parity syndrome outside the stored Hamming positions is also marked
uncorrectable. SEC-DED guarantees apply to up to two bit flips per codeword;
three or more can be misclassified. Corrected counts increment once per decoded
word, including parity-bit corrections, not on every stalled cycle. A detected
double error is never “corrected” or reported as a successful transfer.

Fault controls `fault_enable`, `fault_src_addr`, `fault_beat` and `fault_mask[71:0]`
are sampled at job acceptance. When enabled at synthesis, the mask flips the
selected read beat after encoding and before FIFO storage. Address matching is
the **current burst source address**, not necessarily the original descriptor
source. It is a controlled stored-codeword corruption experiment, not protection
against an AXI payload already corrupted before encoding. Tie these ports low
for normal integration and leave `FAULT_INJECT_ENABLE=0`.

## AXI and failure retirement

Single clock, active-low synchronous core reset. Supported AXI subset: 64-bit,
32-bit byte addresses, aligned INCR, no IDs/exclusives/atomics/narrow transfers,
one read/write burst pair. Integration into a full AXI system requires an adapter
for its additional sideband ports. No host/software address translation is included.

The registered W stage holds data, strobe, last and valid stable while stalled.
A clean word writes with `WSTRB=8'hff`; a poisoned or uncorrectable word uses zero
strobes. After a failure, subsequently loaded stages are also masked. A clean
stage already presented is not changed retroactively. Read data is drained to
RLAST and the full promised write transaction completes through BRESP. The
worker then reports accumulated causes. Sequential mode waits for read end
before starting AW; it uses the same masked-write retirement policy.

Early RLAST logic pads missing beats with poison. Late RLAST logic drains extras
without enqueuing them. Normal-length RRESP failures are tested; malformed RLAST
recovery is implemented but is not included in the verified campaign. A slave
that never returns RLAST/BRESP can stall indefinitely. There is no hardware
timeout/isolation/replay, and simulation watchdogs are not hardware recovery.

Earlier beats/bursts may already have modified destination memory when an error
is reported. No rollback is provided. `completion_bytes` excludes the entire
failed job and is not an exact count of physical destination modifications.
A next descriptor runs only after the failed job has fully drained. Reset cancels
queued and active work without completion; reset the DMA and connected endpoint
together, or otherwise quiesce/isolate the interface externally before reset.

## Completion and instrumentation

`completion_valid` marks a new completion; consecutive cycles can represent
different completions. There is no completion-ready port. Capture every valid
cycle. Metadata remains stable until the next completion.

| Field | Definition |
|---|---|
| `completion_tag`, `completion_priority_high` | Original identity/class |
| `completion_error` | Invalid descriptor or failed job |
| `completion_error_flags[0]` | Invalid descriptor |
| `completion_error_flags[1]` | Non-OKAY RRESP or read-length protocol error |
| `completion_error_flags[2]` | Non-OKAY BRESP |
| `completion_error_flags[3]` | Uncorrectable ECC word |
| `completion_corrected_count` | Corrected words, accumulated across this descriptor's jobs |
| `completion_uncorrectable_count` | Uncorrectable words in jobs processed before failure retirement |
| `completion_bytes`, `completion_bursts` | Successfully acknowledged complete jobs only |
| `completion_latency` | Completion edge minus original acceptance edge |
| `completion_first_wait` | First job acceptance minus original acceptance; rejection wait for invalid input |
| `completion_service_cycles` | Sum of job acceptance-to-retirement intervals, including failed job |
| `completion_wait_cycles` | Latency minus service, including queueing, paused time and selection |

`busy` includes queued and running work. Dispatch events, class credits, queue
counts, epoch tick and cycle counter are exposed for testbench or ILA observation.
Timing counters are edge differences, not the legacy inclusive-count convention.
There is no per-descriptor deadline or timeout output.
