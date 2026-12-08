"""Generate TEP fault-detection datasets with the jkitchin Python simulator.
Design follows Russell, Chiang & Braatz (2000):
  training: 25 h, fault introduced at 1 h  -> 500 samples (3-min sampling)
  testing : 48 h, fault introduced at 8 h  -> 960 samples, fault from sample 161
  fault 0 = normal operation; faults 1-20 = IDV(1)..IDV(20)
  52 variables = XMEAS(1-41) + XMV(1-11)  (agitator XMV(12) excluded, as in the benchmark)
  a different random seed for every run
  d00_val.dat = extra 48 h normal run (threshold calibration, keeps the test set independent)
"""
import sys, os, time, numpy as np
from multiprocessing import Pool
SRC = os.environ.get('TEP_SRC')
if SRC: sys.path.insert(0, SRC)
from tep import TEPSimulator

OUT = sys.argv[1] if len(sys.argv) > 1 else 'data'
DT_REC = 180            # seconds between samples (simulator step = 1 s)

def run(job):
    kind, fault = job
    hours, t_fault = (25.0, 1.0) if kind == 'train' else (48.0, 8.0)
    seed = 1000 + fault + {'train': 0, 'test': 500, 'val': 2000}[kind]
    suffix = {'train': '', 'test': '_te', 'val': '_val'}[kind]
    fn = os.path.join(OUT, f'd{fault:02d}{suffix}.dat')
    if os.path.exists(fn): return fn, 'exists'
    t0 = time.time()
    sim = TEPSimulator(random_seed=seed)
    sim.initialize()
    dist = {fault: (t_fault, 1)} if fault > 0 else None
    r = sim.simulate(duration_hours=hours, disturbances=dist, record_interval=DT_REC)
    X = np.hstack([r.measurements[1:], r.manipulated_vars[1:, :11]])
    np.savetxt(fn, X, fmt='%.6e')
    msg = f'{X.shape} {time.time()-t0:.0f}s' + (f' SHUTDOWN at {r.shutdown_time:.2f} h' if r.shutdown else '')
    return fn, msg

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    # 'val' = an extra, independent normal run used only to set the alarm thresholds
    jobs = [('val', 0)] + [(k, f) for f in range(21) for k in ('test', 'train')]
    with Pool(int(os.environ.get('NPROC', 2))) as p:
        for fn, msg in p.imap_unordered(run, jobs):
            print(fn, msg, flush=True)
