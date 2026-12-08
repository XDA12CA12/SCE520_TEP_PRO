# SCE 520 – Activity 1: Fault detection for the Tennessee Eastman Process

Generalized data-driven fault detection (PCA, dynamic PCA, CVA and a combined detector) following
Russell, Chiang & Braatz (2000), *Chemometr. Intell. Lab. Syst.* 51, 81–93.
The detectors are trained on **normal operation only** – no fault labels are used – and validated on
independent test runs of every available fault (IDV 1–20 of the class simulator).

## Reproduce
**Google Colab (recommended):** open `TEP_fault_detection.ipynb` in Colab and run all cells.
It clones the class simulator (github.com/jkitchin/tennessee-eastman-profbraatz), regenerates the data
(≈45–70 min; or set `GENERATE = False` and upload `data/`), and recreates every table and figure.

**Command line:**
```bash
git clone https://github.com/jkitchin/tennessee-eastman-profbraatz.git
export TEP_SRC=$PWD/tennessee-eastman-profbraatz/src
pip install numpy scipy pandas matplotlib
python generate_data.py data                                   # 43 runs (skip: data/ is included)
python make_figures.py data results 20 d00_val.dat "Generated data"
python make_figures.py tennessee-eastman-profbraatz/data results_benchmark 21 - "Braatz benchmark data"
python summary.py
```

## Files
| File | Purpose |
|---|---|
| `generate_data.py` | Simulates normal + IDV 1–20 runs (closed loop, default decentralized PI control) |
| `tepfd.py` | Detector library: PCA / DPCA (T², Q), CVA (T²s, T²r, Q), thresholds, metrics |
| `run_detection.py` | Train on normal data, test all fault files, compute FAR / detection rate / delay |
| `make_figures.py` | Tables (CSV) and figures, plus the combined detector |
| `summary.py`, `paper_tables.py` | Comparison with Russell et al. (2000) Tables 4–5 |
| `data/` | Generated data: `dXX.dat` training (25 h, fault at 1 h, 500 samples), `dXX_te.dat` testing (48 h, fault at 8 h, 960 samples), `d00_val.dat` independent normal run for alarm limits |
| `results/` | Results on the generated data |
| `results_benchmark/` | Same code on the original Braatz benchmark files (validation of the implementation) |

## Method
* 52 variables (XMEAS 1–41, XMV 1–11), 3-min sampling, autoscaled with normal-training mean/std.
* **PCA**: components by parallel analysis (12). **DPCA**: 2 lags, 29 components. **CVA**: 3 lags, 29 states.
* Statistics: Hotelling T² (score/state space) and Q / T²r (residual space).
* **Alarm limits**: 99th percentile of the independent normal run `d00_val.dat` (target FAR = 1 %).
  Theoretical F / Jackson–Mudholkar limits are also computed (`model_info.json`).
* **Combined detector**: alarm when PCA Q, DPCA Q or CVA T²r exceeds its limit; the three limits are set
  at a common percentile so that the union still gives ≈1 % false alarms on normal data.
* **Metrics** (per fault): detection rate = fraction of alarms after the fault (sample 161 on);
  FAR = alarms on normal data; detection delay = time from fault start to the first of
  **6 consecutive** alarms (as in the paper).

## Results on the generated data (test runs)
| IDV | Fault | PCA Q DR (%) | DPCA Q DR (%) | CVA T²r DR (%) | Combined DR (%) | Combined delay (min) |
|---|---|---|---|---|---|---|
| 1 | A/C feed ratio, B const (str 4) – step | 99.4 | 99.4 | 99.6 | 99.6 | 12 |
| 2 | B composition (str 4) – step | 97.8 | 97.5 | 97.5 | 97.5 | 63 |
| 3 | D feed temperature – step | 0.8 | 0.9 | 1.0 | 0.8 | not detected |
| 4 | Reactor CW inlet temp – step | 98.6 | 100.0 | 99.9 | 100.0 | 3 |
| 5 | Condenser CW inlet temp – step | 27.1 | 30.1 | 71.5 | 57.2 | 3 |
| 6 | A feed loss – step | 100.0 | 100.0 | 99.2 | 100.0 | 3 |
| 7 | C header pressure loss – step | 100.0 | 100.0 | 99.9 | 100.0 | 3 |
| 8 | A,B,C feed composition – random | 94.5 | 91.9 | 93.5 | 95.6 | 69 |
| 9 | D feed temperature – random | 0.8 | 0.8 | 0.6 | 0.6 | not detected |
| 10 | C feed temperature – random | 28.2 | 37.1 | 89.4 | 87.1 | 90 |
| 11 | Reactor CW inlet temp – random | 62.4 | 82.1 | 84.8 | 86.9 | 30 |
| 12 | Condenser CW inlet temp – random | 97.4 | 98.6 | 98.4 | 98.9 | 21 |
| 13 | Reaction kinetics – slow drift | 97.4 | 97.5 | 97.8 | 97.6 | 66 |
| 14 | Reactor CW valve – sticking | 100.0 | 99.9 | 99.9 | 99.9 | 6 |
| 15 | Condenser CW valve – sticking | 0.6 | 1.4 | 1.2 | 1.0 | not detected |
| 16 | Unknown | 20.1 | 29.1 | 95.8 | 94.4 | 27 |
| 17 | Unknown | 90.6 | 94.1 | 98.2 | 98.0 | 21 |
| 18 | Unknown | 86.7 | 87.4 | 89.5 | 89.1 | 99 |
| 19 | Unknown | 12.9 | 26.5 | 98.8 | 98.0 | 6 |
| 20 | Unknown | 40.4 | 47.6 | 77.2 | 75.8 | 96 |

| Statistic | FAR, independent normal test run (%) |
|---|---|
| PCA T2 | 0.52 |
| PCA Q | 1.25 |
| DPCA T2 | 2.09 |
| DPCA Q | 1.15 |
| CVA Ts2 | 2.09 |
| CVA Tr2 | 0.84 |
| CVA Q | 0.94 |
| Combined | 1.25 |

Mean detection rate over all faults except 3, 9, 15 (`results/table_summary_vs_paper.csv`):

| | PCA T² | PCA Q | DPCA T² | DPCA Q | CVA T²s | CVA T²r | CVA Q | Combined |
|---|---|---|---|---|---|---|---|---|
| Russell et al. (2000), benchmark data | 59.8 | 73.0 | 62.0 | 75.7 | 79.2 | 94.4 | 67.0 | – |
| This work, same benchmark files | 60.5 | 73.4 | 62.9 | 75.9 | 76.4 | 94.0 | 72.3 | 93.9 |
| This work, generated data | 57.9 | 73.7 | 58.7 | 77.6 | 75.9 | 93.6 | 70.4 | 92.7 |

## Limitations (reported honestly)
* **Faults 3, 9 and 15 are not detected** by any statistic (detection rate ≈ FAR). Their effect is absorbed
  by the control system and is not visible in the mean or variance of the measurements – the same
  finding as Russell et al. and most of the literature.
* Fault 5 is only partly detected (CVA T²r 72 %): the controllers compensate after about 10 h.
* Faults 6 and 18 shut the simulated plant down (≈6 h and ≈14 h after the fault) with the simulator's
  default controller, so their test files are shorter; both are detected long before shutdown.
* Limits are set from a single 48-h normal run; random-variation faults (10, 11, 16, 20) give
  intermittent alarms, so their detection rates are below 100 %.
* Possible improvements: longer/multiple normal training runs, adaptive or recursive PCA for slow drifts,
  nonlinear methods (kernel PCA, autoencoders), and fault identification with contribution plots or
  supervised classifiers (optional in the brief).
