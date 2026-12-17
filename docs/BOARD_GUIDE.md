# Optional Basys 3 self-test

This is a complete standalone demonstration wrapper for a Basys 3. It is not a
PCIe endpoint or a DDR experiment. For another board, keep the core and provide
that board's clock/reset/memory wrapper and constraints instead of these pins.

## What runs

The wrapper synchronizes switches and reset, initializes a 16 KiB internal RAM,
submits a 1,024-byte normal descriptor, then submits a 32-byte high descriptor
while normal work is active. The full scheduler, ECC FIFO and overlapping worker
are used. After both tagged completions, the wrapper reads back destination RAM
and checks it against known source patterns. No CPU or testbench memory writes
are needed on the FPGA. Fault injection is enabled explicitly in this wrapper.

| Item | Address / value |
|---|---|
| Normal source → destination | `0x0000 → 0x2000`, 1,024 B |
| High source → destination | `0x0800 → 0x2800`, 32 B |
| Fault location | High burst, beat 0, encoded data bit 2; add bit 4 for double fault |
| Clock | Board oscillator, 100 MHz target |
| RAM | 2,048 × 64-bit words, synchronous read, intended block-RAM inference |

The RAM module is a restricted endpoint for these addresses and transactions,
not a general-purpose production AXI RAM. Actual BRAM inference/resource use and
100 MHz closure must be checked in the local Vivado reports.

## Run

1. Build with `scripts/build_basys3.tcl` using Vivado with Artix-7 support.
2. Review `results/basys3` timing, utilization, DRC and CDC reports. The script
   stops if checked setup/hold timing fails. Other report findings still need review.
3. Connect the Basys 3 USB programming cable, power it on, open Hardware Manager,
   select the detected device and program `results/basys3/dma_basys3_demo.bit`.
4. Set SW1/SW0, press and release the center button to restart the complete test.
   The switches are captured after RAM initialization. Keep them steady during reset.
5. Observe LEDs 0–7; ignore LEDs 8–15, which are not used by this wrapper.

| SW1 SW0 | Experiment | Expected LEDs after completion (0–6) |
|---|---|---|
| 00 | Clean | LD1, LD5, LD6 on; LD0, LD2, LD3, LD4 off |
| 01 | One codeword bit flipped | LD1, LD3, LD5, LD6 on; LD0, LD2, LD4 off |
| 10 or 11 | Two codeword bits flipped | LD1, LD4, LD5, LD6 on; LD0, LD2, LD3 off |

LD1 means **the selected experiment behaved as expected**, including detection
and containment of the deliberately failed high-priority transfer in double-fault
mode. It does not mean that transfer succeeded. LD2 means an unexpected status,
count, or RAM comparison failed. LD0 is activity; LD7 is a slow heartbeat.

| LED | Meaning |
|---|---|
| LD0 | Initializing/running/checking |
| LD1 | Experiment completed with expected result |
| LD2 | Unexpected result, sticky until reset |
| LD3 | A corrected word was reported |
| LD4 | An uncorrectable word was reported |
| LD5 | Normal descriptor completed |
| LD6 | High descriptor completed |
| LD7 | Heartbeat |

For ILA, the wrapper marks completion tag, error causes, ECC counts and latency
for debug. An ILA core is **not** inserted automatically; use Vivado Set Up Debug,
rebuild, and trigger on `completion_valid`. Add core dispatch/budget signals if
needed. Record hardware measurements separately from `results/` simulation data.

All four switch cases were simulated using `dma_demo_tb`. No physical board
measurement or prebuilt bitstream is supplied.
