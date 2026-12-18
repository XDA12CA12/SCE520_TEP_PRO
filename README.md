# SCE 520 – Intelligent Process Control: graded activities

KFUPM, Term 261. This repository holds the programs, data and results of the three graded activities.
This one README explains every activity: what it does, what each file is for, how to run it and what came out.

| Folder | Activity | Tools | Report |
|---|---|---|---|
| `activity1_fault_detection/` | 1. Fault detection for the Tennessee Eastman process (TEP) | Python, Google Colab | Project report, Part A |
| `activity2_ricker_control/` | 2. Plantwide decentralized control of the TEP (Ricker, 1996) | MATLAB / Simulink | Project report, Part B |
| `activity3_matlab_hysys/` | 3. MATLAB–Aspen HYSYS framework with an operator HMI | MATLAB, Aspen HYSYS V10 | Conference paper |

Reports in this repository (top folder):
* `SCE 520 Project Report ….pdf` – combined report for Activities 1 and 2
* `A MATLAB–Aspen HYSYS Framework ….pdf` – conference-style paper for Activity 3

---

## Activity 1 – Fault detection for the Tennessee Eastman process

**Goal.** Detect faults in the TEP without knowing which fault has happened. The detectors are trained on
normal operation only and then tested on every fault (IDV 1–20). For each fault we report the detection
rate, the false alarm rate (FAR) and the detection delay. The method follows Russell, Chiang & Braatz (2000).

### Files
| File / folder | What it is for |
|---|---|
| `TEP_fault_detection.ipynb` | Colab notebook that runs everything: downloads the class simulator, makes the data, trains the detectors, makes all tables and figures |
| `generate_data.py` | Simulates the normal run and the 20 fault runs with the class TEP simulator |
| `tepfd.py` | The detectors: PCA, dynamic PCA (DPCA) and CVA, their statistics (T², Q, T²s, T²r), alarm limits and metrics |
| `run_detection.py` | Trains on normal data, tests every fault file, computes detection rate, FAR and delay |
| `make_figures.py` | Makes the result tables (CSV) and figures, including the combined detector |
| `summary.py`, `paper_tables.py` | Compare our numbers with Russell et al. (2000) |
| `data/` | Generated data: `dXX.dat` training runs (25 h, fault at 1 h), `dXX_te.dat` test runs (48 h, fault at 8 h), `d00_val.dat` extra normal run used for the alarm limits |
| `results/` | Results on our generated data (tables and figures) |
| `results_benchmark/` | Same code on the original Braatz benchmark data, used to check the code against the paper |

### How to run
Open `TEP_fault_detection.ipynb` in Google Colab and run all cells (data generation takes about 45–70 min;
to skip it, set `GENERATE = False` and upload the `data/` folder). Every table and figure is recreated.

### Method in short
* 52 variables (XMEAS 1–41, XMV 1–11), 3-min sampling, scaled with the normal-data mean and standard deviation.
* PCA: 11 components (parallel analysis). DPCA: 2 lags, 22 components. CVA: 3 lags, 29 states.
* Alarm limits: 99th percentile of the independent normal run, so FAR ≈ 1 %.
* Combined detector: alarm when PCA Q, DPCA Q or CVA T²r is above its limit.
* Detection delay: time from the fault to the first of 6 alarms in a row.

### Main results
* Mean detection rate (faults 3, 9, 15 excluded): CVA T²r 93.6 %, combined detector 92.7 %, PCA Q 73.7 %, PCA T² 57.9 %. FAR about 1 %.
* On the benchmark data our code gives almost the same numbers as the paper (e.g. CVA T²r 94.0 % vs 94.4 %), which confirms the implementation.
* Faults 3, 9 and 15 cannot be detected by any method: the control system hides their effect. This agrees with the literature.
* Faults 6 and 18 shut the simulated plant down (about 6 h and 14 h after the fault) but are detected long before that.

---

## Activity 2 – Plantwide decentralized control (Ricker, 1996)

**Goal.** Reproduce Ricker's decentralized PI control structure for the TEP, identify its controlled,
manipulated and disturbance variables and loop pairings, simulate it, compare with the paper and discuss
differences, limitations and improvements.

### Files
| File / folder | What it is for |
|---|---|
| `run_all_figures.m` | **The only file to run.** Settles the plant at the paper's base case, runs all cases and saves the figures |
| `MultiLoop_mode1.mdl`, `MultiLoop_mode3.mdl` | Ricker's Simulink models of the plant with the control structure |
| `TElib.mdl` | Library of Ricker's PI controller blocks used by the models |
| `Mode_1_Init.m`, `Mode_3_Init.m`, `Mode1xInitial.mat`, `Mode3xInitial.mat` | Initial settings and initial states loaded by the models |
| `TEplot.m` | Plotting script from the original archive |
| `temexd_mod.mexw64`, `temexd_mod.c`, `teprob_mod.h` | Ricker's revised TE plant code (compiled for Windows 64-bit, and its source) |
| `README_original_TE_archive.txt` | Notes from the original TE code archive |
| `control_structure.png` | Diagram of the control structure and loop pairings |
| `results/` | Our Simulink results: `Fig06`–`Fig09`, `Fig13` (PNG and FIG) and `all_results.mat` |
| `previews/` | Expected results from an independent re-implementation, used to check the settings |
| `TE_mode1_auto.slx` | Working copy of the model, created automatically by `run_all_figures.m` |

### How to run
Make `activity2_ricker_control` the MATLAB current folder (Windows 64-bit), open `run_all_figures.m`
and press **Run**. The figures appear in `results/`. A warning that `TElib` was saved with an older
Simulink version can be ignored.

### Control structure in short
* 12 manipulated variables (XMV 1–12); controlled variables include 7 flows, production rate, stripper,
  separator and reactor levels, reactor pressure, reactor and separator temperatures, %G in the product,
  and two reactor-feed compositions (yA, yAC).
* Production is set by one production index Fp that moves all flows in ratio. Levels, pressure and
  compositions trim these ratios; %G sets the D/E ratio by feedforward plus feedback.
* Disturbances simulated: IDV(8) (random A, B, C feed composition) and IDV(13) (slow drift in reaction kinetics).

### Cases and results (our Simulink run)
| Paper figure | Test | Result |
|---|---|---|
| Fig. 6 | Production −15 % | 22.9 → 19.4 m³/h, finished by about 14 h, smooth; feeds moved in ratio |
| Fig. 7 | Reactor pressure 2705 → 2645 kPa | Undershoot to about 2625 kPa, settled at 2645 kPa by about 6 h |
| Fig. 8 | %G 53.8 → 43.8 | 43.8 % reached by about 8 h; temporary cost peak about 340 $/h |
| Fig. 9 | IDV(8) plus setpoint changes at 20 h and 30 h | All setpoint changes followed; A feed valve moved between 0 and 65 % |
| Fig. 13 | IDV(8) + IDV(13), with and without analysers | Mean cost 208 $/h with analysers, 213 $/h without (paper: 188 and 249 $/h) |

Differences from the paper (simulator version, starting point, one retuned loop, missing override loops)
and the limitations and improvements are explained in the project report, Part B.

---

## Activity 3 – MATLAB–Aspen HYSYS framework

**Goal.** A reusable MATLAB framework connected to an Aspen HYSYS dynamic simulation: MANUAL/AUTO
switching, step tests, logging of Time, PV, SP and OP to CSV, reading and changing controller tuning, and
an operator HMI with live plots, as a base for future AI applications.

### Files
| File / folder | What it is for |
|---|---|
| `plant_hmi.m` | **The whole framework in one file:** HMI window, HYSYS connection, automatic controller search, loop read/write, step tests, CSV export |
| `plant.hsc` | Aspen HYSYS V10 dynamic case: atmospheric crude column `T-100` of a crude distillation unit |
| `data/run_20261216_054154.csv` | Sample run: Time and PV, SP, OP of all five controllers |
| `data/steptest_OffGasFC_OPstep_20261216_053814.csv` | Open-loop step test on Off Gas FC |
| `data/tuning_log.csv` | Tuning changes made from MATLAB (date, loop, time, old and new Kc, Ti, Td) |

### How to run
1. Keep `plant_hmi.m` and `plant.hsc` in the same folder (Windows, MATLAB and Aspen HYSYS installed).
2. In HYSYS open **Dynamics → Integrator** and tick **Real Time** (factor 1). Without it HYSYS runs far
   faster than real time and the operator cannot follow the plant.
3. In MATLAB make that folder the current folder and type `plant_hmi` (or open the file and press Run).
4. The HMI finds the five controllers (Cond LC, Reb LC, Off Gas FC, Diesel FC, AGO FC) and shows live trends.
5. Use the buttons to switch MANUAL/AUTO, send SP or OP, read or apply tuning, or start a step test.
6. Press **STOP and save**: all data are written to the `data/` folder.

`plant_hmi('demo')` runs the same HMI on two simulated loops without HYSYS.

### What the HMI does
| Area | Function |
|---|---|
| Control loop list and readout | Select a loop; shows time, PV, SP, OP |
| MANUAL / AUTO | Switch the controller mode |
| Send SP / Send OP | New setpoint (Auto) or valve output in % (Manual) |
| Controller tuning | Read Kc, Ti, Td from HYSYS and apply new values; every change logged |
| Step test | OP step (open loop) or SP step (closed loop), chosen size and hold time, saved to CSV automatically |
| Live plots | PV and SP (top), OP (bottom) |
| Run / Hold, Save CSV, STOP and save | Integrator control and data export |

### Validation results
| Task | Result |
|---|---|
| Connection | Case opened, 5 controllers found inside the column, values updated every 0.5 s |
| MANUAL/AUTO, SP/OP | Mode and values changed in HYSYS |
| Tuning | Off Gas FC Kc 0.05 → 0.1 confirmed on the HYSYS Parameters page, then set back; both logged |
| Step test | Off Gas FC OP 71.8 → 73.8 % for 120 s and back: flow rose briefly, then fell steadily (inverse response through column pressure), then slowly recovered; saved to CSV |
| Data export | Run file, step-test file and tuning log written to `data/` |

---

## References
* E. L. Russell, L. H. Chiang, R. D. Braatz, *Chemometr. Intell. Lab. Syst.* 51, 81–93, 2000.
* J. J. Downs, E. F. Vogel, *Comput. Chem. Eng.* 17, 245–255, 1993.
* N. L. Ricker, *J. Process Control* 6(4), 205–221, 1996.
* TEP Python simulator: github.com/jkitchin/tennessee-eastman-profbraatz
