#!/usr/bin/env python3
"""Summarize supplied/regenerated Verilator CSVs. Optional plots need matplotlib."""
from pathlib import Path
import csv,json
ROOT=Path(__file__).resolve().parents[1];R=ROOT/'results'
def rows(name):return list(csv.DictReader((R/(name+'.csv')).open()))
def latency(name,scenario,tag):
    return int(next(x['latency_cycles'] for x in rows(name) if x['scenario']==scenario and int(x['tag'])==tag))
comparison=[]
for label,scenario,tag in [('Urgent 32 B during normal 4 KiB','urgent_during_4k',2),('Normal 256 B during high flood','priority_flood',1),('Normal 4 KiB with urgent arrival','urgent_during_4k',1)]:
    comparison.append([label]+[latency(f'mode{m}_seed1',scenario,tag) for m in range(3)])
with (R/'scheduler_comparison.csv').open('w',newline='') as f:
    w=csv.writer(f);w.writerow(['scenario','mode0_cycles','mode1_cycles','mode2_cycles']);w.writerows(comparison)
sweep=[]
for o in (0,1):
 for e in (0,1):
  for x in rows(f'sweep_o{o}_e{e}'):
   load=int(x['scenario'].split('_')[1][-1]);fast=int(x['scenario'].split('_')[2][-1]);n=int(x['requested_bytes']);c=int(x['latency_cycles'])
   sweep.append(dict(overlap=o,ecc=e,load=load,fast=fast,payload_bytes=n,latency_cycles=c,latency_ns=c*10,payload_gbps=n*8/(c*10),bursts=int(x['bursts'])))
with (R/'performance_sweep.csv').open('w',newline='') as f:
    w=csv.DictWriter(f,fieldnames=list(sweep[0]));w.writeheader();w.writerows(sweep)
# Meaningful paired checks: actual data is validated by the SV testbench.
for o in (0,1):
 for load in range(4):
  for fast in (0,1):
   a=[x for x in sweep if x['overlap']==o and x['load']==load and x['fast']==fast and x['ecc']==0]
   b=[x for x in sweep if x['overlap']==o and x['load']==load and x['fast']==fast and x['ecc']==1]
   assert [x['latency_cycles'] for x in a]==[x['latency_cycles'] for x in b], 'ECC changed functional cycle count'
for x in sweep:
 if x['fast']==0:
  y=next(z for z in sweep if z['overlap']==x['overlap'] and z['ecc']==x['ecc'] and z['load']==x['load'] and z['fast']==1 and z['payload_bytes']==x['payload_bytes'])
  assert x['latency_cycles']-y['latency_cycles']==(1 if x['payload_bytes']<=64 else 0)
small=[x for x in sweep if x['overlap']==1 and x['ecc']==1 and x['load']==0 and x['fast']==1 and x['payload_bytes']<=56]
md='''# Measured simulation results

Generated from CSVs by `scripts/summarize_results.py`. Clock period: 10 ns.
These are behavioral Verilator results, not measured FPGA timing or throughput.
The memory model inserts a bubble between read beats; randomized stalls are
used in the stress portions. All comparison modes use the same worker and memory.

## Scheduler tradeoffs (cycles, seed 1)

| Workload | Run to completion (0) | Burst priority (1) | Budgeted priority (2) |
|---|---:|---:|---:|
'''
for c in comparison:md+='| '+' | '.join(map(str,c))+' |\n'
md+='''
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
'''
for x in small:md+=f"| {x['payload_bytes']} | {x['latency_cycles']} | {x['latency_ns']} | {x['payload_gbps']:.3f} |\n"
md+='''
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
'''
(R/'RESULTS.md').write_text(md)
try:
 import matplotlib
 matplotlib.use('Agg')
 import matplotlib.pyplot as plt
 fig,axes=plt.subplots(1,2,figsize=(11,4.5),layout='constrained')
 for o,label in [(0,'Sequential'),(1,'Overlapping')]:
  a=[x for x in sweep if x['overlap']==o and x['ecc']==1 and x['load']==0 and x['fast']==1 and x['payload_bytes']<=64]
  axes[0].plot([x['payload_bytes'] for x in a],[x['latency_cycles'] for x in a],'o-',label=label)
  axes[1].plot([x['payload_bytes'] for x in a],[x['payload_gbps'] for x in a],'o-',label=label)
 axes[0].set_ylabel('Acceptance-to-completion cycles');axes[1].set_ylabel('Effective payload Gbit/s (10 ns clock)')
 for ax in axes:ax.set_xlabel('Payload bytes');ax.grid(alpha=.25);ax.legend()
 fig.suptitle('Isolated small transfers • ECC enabled • load 0 • fast path enabled\nBehavioral simulation; scheduler mode 1 without budget throttling',fontsize=11)
 fig.savefig(R/'small_packet_comparison.png',dpi=180);plt.close(fig)
except ImportError:print('matplotlib missing: CSV and report saved; plot skipped')
print('Results summarized and paired fast-path/ECC cycle checks passed.')
