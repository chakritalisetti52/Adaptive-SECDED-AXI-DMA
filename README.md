# Final combined DMA project

**FPGA Implementation of a SEC-DED-Protected Adaptive AXI DMA Controller with Budget-Aware Priority Scheduling**

This standalone package combines the fast descriptor path and read/write overlap,
load-adaptive bursts, SEC-DED protection, and the selected IEEE-journal-inspired
budget scheduler. It replaces the REV_C worker; no files from an earlier ZIP are
needed. The core is synthesizable SystemVerilog with a 64-bit data path and 32-bit
byte addresses. An optional Basys 3 design connects it to internal test RAM.

**Status:** implemented and verified in behavioral simulation. Vivado synthesis,
routed timing, resource use, power, and physical FPGA operation remain unmeasured.
There is no PCIe endpoint, host driver, DDR controller, or AXI-Lite register bank.
The external control interface is the descriptor ready/valid port.

## What is included

| Feature | Implementation |
|---|---|
| Descriptors and priorities | Separate normal/high queues, tags, saved per-descriptor context |
| Real idle fast path | Eligible high-priority packets up to 64 B save one actual selection cycle |
| Adaptive bursts | 16/8/4/2 beats for `system_load=0/1/2/3`; fixed 8 if disabled |
| Safe fragmentation | Remaining length, FIFO capacity, both 4 KiB boundaries, budget, AXI length cap |
| SEC-DED | Extended Hamming (72,64) protects buffered payload; correction/detection counts per descriptor |
| Read/write overlap | Write a decoded beat while later read beats arrive within the same burst pair |
| Journal-inspired addition | Periodic per-class payload budgets and arbitration at retired burst boundaries |
| Failure handling | Tagged cause bits, poison masking, AXI drain, clean next-transfer recovery |
| Measurement | Latency, first wait, service time, wait time, confirmed bytes/bursts |
| Controls for comparison | Scheduler modes 0/1/2; ECC and overlap parameters; runtime fast/adaptive enables |
| Board demonstration | Optional Basys 3 internal-RAM self-test, clean/single/double fault modes |

## First run: Vivado on Windows

Extract so this README is at `C:/DMA_FINAL/README.md`. If the ZIP adds an outer
folder, move the inner `DMA_FINAL` folder there. Use forward slashes and braces.
In the **Vivado Tcl console**, enter:

```tcl
source {C:/DMA_FINAL/scripts/create_vivado_project.tcl}
launch_simulation
run all
```

Expected summary: `FINAL PASS mode=2 checked_completions=65`.
The GUI script defaults to `xc7a35tcpg236-1` for simulation. For another FPGA,
set `dma_part` before sourcing. Do not implement the exposed core ports as
physical board pins; use a suitable system wrapper.

Select another self-checking simulation:

```tcl
close_sim
set_property generic {} [get_filesets sim_1]
set_property top secded_64_tb [get_filesets sim_1]
launch_simulation
run all
```

Expected: `SECDED PASS checks=21032`. Other tops:

| Simulation top | Expected marker |
|---|---|
| `dma_final_tb` | `FINAL PASS ... checked_completions=65` |
| `secded_64_tb` | `SECDED PASS checks=21032` |
| `dma_fault_tb` | `DMA_FAULT PASS ... checked_completions=5259` |
| `budget_epoch_tb` | `BUDGET_EPOCH PASS` |
| `dma_sweep_tb` | `SWEEP PASS ... checked_completions=112` |
| `dma_demo_tb` | `DEMO_ALL PASS modes=4` |

To run the complete suite from a **Vivado-enabled command prompt**:

```bat
cd /d C:\DMA_FINAL
vivado -mode batch -source scripts/run_xsim.tcl
```

XSIM outputs go under `results/xsim`. The supplied results in `results/` were
produced with Verilator, not Vivado. For Linux/WSL with Verilator and C++/make:

```bash
python3 scripts/run_verilator.py --seeds 5
python3 scripts/summarize_results.py
```

The summary uses Python's standard library; matplotlib is optional for the plot.
`--quick --seeds 1` runs ECC, budget epoch and the default integration smoke test.
`--extras-only` runs the demo and packet sweeps without repeating the main suite.
The runner uses `--output-split 0` for compatibility with the tested Verilator wheel.

## Optional Basys 3 demonstration

Only for **Digilent Basys 3, Artix-7 XC7A35T-CPG236-1**, with its 100 MHz oscillator:

```bat
vivado -mode batch -source scripts/build_basys3.tcl
```

This builds `results/basys3/dma_basys3_demo.bit` after synthesis/routing and timing
checks. The script has not been executed here; review the generated DRC, CDC and
timing reports. In Hardware Manager, connect to the board and select that file.
Follow [docs/BOARD_GUIDE.md](docs/BOARD_GUIDE.md) for switches and LEDs. The same
self-test RTL passed simulation in all four switch settings. A bitstream is not
included because Vivado and a physical board were unavailable.

## Core-only synthesis and comparisons

```bat
vivado -mode batch -source scripts/synth_ooc.tcl -tclargs xc7a35tcpg236-1 2 1 1
```

Arguments are actual FPGA part, scheduler mode, ECC enable, overlap enable.
Repeat with `2 0 1` and `2 1 0` to measure ECC and overlap costs, and `0 1 1` /
`1 1 1` for scheduler controls. This produces out-of-context synthesis reports,
not routed performance or a board bitstream. The 10 ns clock is a target to test.

## Results and reading order

- [results/RESULTS.md](results/RESULTS.md): measured results and tradeoffs.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): precise behavior and interface contract.
- [docs/PROJECT_EXPLANATION.md](docs/PROJECT_EXPLANATION.md): overall project and evaluation explanation.
- [docs/REFERENCES.md](docs/REFERENCES.md): source papers and bounded novelty claim.
- [docs/VALIDATION.md](docs/VALIDATION.md): verified coverage and remaining hardware evidence.
- [docs/BOARD_GUIDE.md](docs/BOARD_GUIDE.md): optional standalone FPGA demo.

The selected extra feature is adapted from **AXI-REALM**, *IEEE Transactions on
Computers*, 74(9), 3072–3086, 2025, DOI **10.1109/TC.2025.3584530**. This package
implements DMA-local budgeting and fragmentation, not the full AXI-REALM system.
Integration alone does not establish a new publishable research contribution.
