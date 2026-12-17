# Paper mapping and claim boundaries

## Base paper 1 — supplied by the user

Karthick R B and Jayakrishnan P, “AXI-Based DMA Architecture with Latency
Optimization on Small Packet Transfer in PCIe-based FPGA Systems,” NEleX, 2026.
DOI: https://doi.org/10.1109/NELeX69209.2026.11590490

Used for the descriptor/priority fast-path concept and overlapping read/write
coordination. This implementation is a 64-bit memory-to-memory core. Its one-cycle
idle bypass and bounded worker are engineering adaptations, not a reproduction
of the paper's PCIe system or its reported device/clock/latency measurements.

## Base paper 2 — supplied by the user

S. Arun and R. K. Megalingam, “Design and Verilog Implementation of an Adaptive
SEC-DED Based Fault-Tolerant DMA Controller with Dynamic Burst Optimization,”
ICCPCT, 2026. DOI: https://doi.org/10.1109/ICCPCT70290.2026.11654669

Used for payload SEC-DED and load-based burst selection. The implementation uses
an explicit extended-Hamming (72,64) codec and the inherited four load levels.
Detected double errors fail the descriptor and suppress affected writes; they
are not correctable data. The coded buffer is the defined protection region.

Both supplied base papers are conference papers. They are not presented as the
IEEE journal source required for the added feature.

## Selected extra source — IEEE JOURNAL

Thomas Benz, Alessandro Ottaviano, Chaoqun Liang, Robert Balas, Angelo Garofalo,
Francesco Restuccia, Alessandro Biondi, Davide Rossi and Luca Benini,
“AXI-REALM: Safe, Modular and Lightweight Traffic Monitoring and Regulation for
Heterogeneous Mixed-Criticality Systems,” **IEEE Transactions on Computers**,
vol. 74, no. 9, pp. 3072–3086, 2025.

- DOI: https://doi.org/10.1109/TC.2025.3584530
- IEEE record: https://ieeexplore.ieee.org/document/11072519/
- Institutional bibliographic record: https://cris.unibo.it/handle/11585/1025792
- Authors' manuscript: https://arxiv.org/html/2501.10161v2

AXI-REALM provides the selected ideas of periodic traffic budgets and transfer
fragmentation. Here they are adapted inside one DMA: two class queues, payload
credit reserved at dispatch, and switching after a complete bounded job retires.
The cited publication is the journal article; the manuscript is an accessible
technical reading copy. This package does not implement the paper's full ingress/
egress regulator, multi-manager isolation, subordinate timeouts, bus guard or
interconnect-wide guarantees. Its ASIC performance/area results are not our results.

## What to call your contribution

“Integration and evaluation of SEC-DED-protected adaptive DMA with a journal-inspired
budget-aware priority scheduler” is an accurate project contribution. The project
compares the integrated features under controlled traffic and fault injection.
The budget concept itself belongs to prior work. A new combination or measured
benefit alone is not evidence of worldwide research novelty; establishing that
would need a broader literature review and a distinct new method/result.

## Implementation references

- AMD ECC overview: https://docs.amd.com/r/en-US/pg313-network-on-chip/ECC
  (SEC-DED width/capability context; this is a portable custom codec, not AMD IP.)
- Digilent Basys 3 master pin map:
  https://github.com/Digilent/digilent-xdc/blob/master/Basys-3-Master.xdc
- AMD Vivado UG900 simulation command options:
  https://docs.amd.com/r/2023.1-English/ug900-vivado-logic-simulation/xelab-xvhdl-and-xvlog-xsim-Command-Options

Do not compare the included cycle counts directly with a paper using different
bus width, clock, workload, descriptor path, memory model or measurement endpoints.
