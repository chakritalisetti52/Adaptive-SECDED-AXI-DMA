#!/usr/bin/env python3
"""Rebuild and run the self-checking final-project regression. Requires Verilator+C++/make."""
import argparse,csv,os,pathlib,re,shutil,subprocess
ROOT=pathlib.Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('--verilator',default=os.environ.get('VERILATOR','verilator'))
p.add_argument('--seeds',type=int,default=5);p.add_argument('--quick',action='store_true');p.add_argument('--extras-only',action='store_true');args=p.parse_args()
exe=shutil.which(args.verilator)
if not exe:raise SystemExit('Verilator missing; specify --verilator or use Vivado scripts.')
results=ROOT/'results';results.mkdir(exist_ok=True);build=ROOT/'build';build.mkdir(exist_ok=True)
rtl=sorted(map(str,(ROOT/'rtl').glob('*.sv')))
def run(cmd,log,expected=None):
    with log.open('w') as f:r=subprocess.run(cmd,cwd=ROOT,stdout=f,stderr=subprocess.STDOUT)
    t=log.read_text()
    if r.returncode or (expected and expected not in t) or re.search(r'%Error|FAIL |FAIL:|FATAL|Assertion failed',t):
        raise SystemExit(f'FAILED {log.name}\n{t[-6000:]}')
    print('PASS',log.name,flush=True)
def compile_tb(name,top,mem=None,params=()):
    out=build/name
    sources=rtl+[str(ROOT/'tb'/f'{top}.sv')]+([str(ROOT/'tb'/mem)] if mem else [])
    if top=='dma_demo_tb':sources+=sorted(map(str,(ROOT/'demo').glob('*.sv')))
    run([exe,'--binary','--timing','--assert','--output-split','0','--top-module',top,'--Mdir',str(out),'-j','2',*params,*sources],results/f'build_{name}.log')
    return str(out/f'V{top}')
if not args.extras_only:
    run([exe,'--lint-only','--timing','--assert','--top-module','dma_final_top',*rtl],results/'rtl_lint.log')
    for name,top,marker in [('ecc_unit','secded_64_tb','SECDED PASS checks=21032'),('epoch','budget_epoch_tb','BUDGET_EPOCH PASS')]:
        binary=compile_tb(name,top);run([binary],results/f'{name}.log',marker)
    summary=[]
    configs=[(f'mode{m}',[f'-GSCHED_MODE={m}'],m) for m in range(3)]
    if args.quick:configs=configs[2:]
    else:configs += [('sequential',['-GOVERLAP_ENABLE=0'],2),('ecc_off',['-GECC_ENABLE=0'],2),('q3_fifo8',['-GQUEUE_DEPTH=3','-GFIFO_DEPTH=8'],2),('q1_fifo24',['-GQUEUE_DEPTH=1','-GFIFO_DEPTH=24'],2)]
    for name,params,mode in configs:
        binary=compile_tb(name,'dma_final_tb','axi_memory_model_stress.sv',params)
        for seed in range(1,(args.seeds if name.startswith('mode') else 1)+1):
            suffix=f'{name}_seed{seed}'
            run([binary,f'+seed={seed}',f'+csv={results/suffix}.csv'],results/f'{suffix}.log',f'FINAL PASS mode={mode} checked_completions=65')
            summary.append((name,seed,65,'PASS'))
    if not args.quick:
        for overlap in (0,1):
            binary=compile_tb(f'faults{overlap}','dma_fault_tb','axi_memory_model_stress.sv',[f'-GOVERLAP_ENABLE={overlap}'])
            run([binary,'+seed=7',f'+csv={results}/faults{overlap}.csv'],results/f'faults{overlap}.log','DMA_FAULT PASS')
    with (results/'regression_runs.csv').open('w',newline='') as f:
        w=csv.writer(f);w.writerow(['configuration','stall_seed','checked_completions','status']);w.writerows(summary)
if not args.quick:
    binary=compile_tb('demo','dma_demo_tb')
    run([binary],results/'demo.log','DEMO_ALL PASS modes=4')
    for overlap in (0,1):
        for ecc in (0,1):
            name=f'sweep_o{overlap}_e{ecc}'
            binary=compile_tb(name,'dma_sweep_tb','axi_memory_model_stress.sv',
                              [f'-GOVERLAP_ENABLE={overlap}',f'-GECC_ENABLE={ecc}'])
            run([binary,f'+csv={results/name}.csv'],results/f'{name}.log','checked_completions=112')
print('REQUESTED FINAL REGRESSIONS PASS',flush=True)
