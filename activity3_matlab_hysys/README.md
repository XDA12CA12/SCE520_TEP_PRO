# SCE 520 – Activity 3: MATLAB–Aspen HYSYS framework

A MATLAB operator interface (HMI) connected to an Aspen HYSYS **dynamic** simulation through COM.
It provides plant operation, MANUAL/AUTO switching, step testing, data logging to CSV and
controller tuning, and is built as a reusable base for system identification and future AI control.
It extends the course connectivity example.

## Files
| File | Content |
|---|---|
| `plant_hmi.m` | The whole framework in one file: HMI, HYSYS connection, controller search, loop read/write |
| `plant.hsc` | Aspen HYSYS dynamic case: crude distillation unit (atmospheric column `T-100`) |
| `data/` | Sample datasets recorded with the HMI (see below) |

## Requirements
Windows, MATLAB (R2016b or newer), Aspen HYSYS. Tested with **Aspen HYSYS V10**.

## How to run
1. Keep `plant_hmi.m` and `plant.hsc` in the same folder.
2. Open `plant.hsc` in HYSYS. In **Dynamics → Integrator**, tick **Real Time** (desired factor 1)
   and start the integrator. Real time makes the plant respond at clock speed, as a real plant would.
3. In MATLAB, make that folder the current folder, open `plant_hmi.m` and press **Run**.

The program connects to HYSYS, finds every PID controller automatically (in the main flowsheet
and inside the column) and opens the HMI window.

## Operator interface
| Area | Function |
|---|---|
| Control loop list | Select the loop to display and operate |
| Readout | Simulation time, PV, SP and OP of the selected loop |
| MANUAL / AUTO | Switch the controller mode |
| Send SP / Send OP | Write a new setpoint (Auto) or valve output in % (Manual) |
| Controller tuning | *Read from HYSYS* shows Kc, Ti, Td; *Apply to HYSYS* writes new values. Every change is logged with old and new values |
| Step test | OP step (open loop, Manual) or SP step (closed loop, Auto) with chosen size and hold time; optional return to the starting value; result saved to CSV automatically |
| Live plots | PV and SP (top) and OP (bottom) of the selected loop, last 30 min of simulation time |
| Run / Hold | Start or pause the HYSYS integrator |
| Save CSV / STOP and save | Export all recorded data; STOP also closes the HMI |

## Recorded data (`data/`)
Data are sampled every 0.5 s and saved in CSV format (columns named `<loop>_PV`, `<loop>_SP`, `<loop>_OP`).

| File | Content |
|---|---|
| `run_20261216_054154.csv` | Time, PV, SP and OP of all five controllers for the whole session, including the step test and the tuning change |
| `steptest_OffGasFC_OPstep_20261216_0538….csv` | Open-loop step test on Off Gas FC: Time, PV, SP, OP |
| `tuning_log.csv` | Date, loop, simulation time, old Kc/Ti/Td, new Kc/Ti/Td |

## Validation (performed on the HYSYS case)
| Brief task | Test performed | Result |
|---|---|---|
| 1. MATLAB–HYSYS communication | Run `plant_hmi.m` | Case opened; 5 controllers found inside `T-100`: Cond LC, Reb LC, Off Gas FC, Diesel FC, AGO FC; live PV/SP/OP read every 0.5 s |
| 2. MANUAL/AUTO switching | MANUAL / AUTO buttons | Mode changed in HYSYS and shown in the HMI |
| 3. Step test | Off Gas FC, OP step +2 %, hold 120 s, return to start | OP 71.8 → 73.8 → 71.8 %; off-gas flow responded (≈2.488 → 2.473 ×10⁻³) and recovered after the valve returned |
| 4. Time, PV, SP, OP to CSV | Automatic step-test file and STOP and save | CSV files written to `data/` |
| 5. Tuning read/modify | Off Gas FC Kc 0.05 → 0.1 → 0.05 | New value confirmed on the HYSYS controller Parameters page; changes logged in `tuning_log.csv` |
| 6. Operator HMI | Whole session | Live plots and controls worked throughout |

**Observations**
* Without Real Time, HYSYS ran several hundred times faster than real time; a manual output step
  then emptied a drum within seconds and the HYSYS flash calculation failed. Real Time solved this.
* In the example case several loops were saturated (Diesel FC and AGO FC at 100 % output, very low
  flows), i.e. the column was not at its design operating point in dynamic mode. The HMI showed this
  clearly. The open-loop step test was therefore carried out on the Off Gas flow loop.
* Opening the off-gas valve decreased the measured off-gas flow, an interaction through the column
  pressure rather than a simple valve response.

## Program structure (inside `plant_hmi.m`)
```
plant_hmi               HMI window, live plots, timer-based acquisition, step tests, CSV export
hysys_connect           COM connection (actxserver), opens the case, finds column sub-flowsheets
hysys_find_controllers  lists all PID controllers (main flowsheet and inside columns)
hysys_loop              one control loop: read PV/SP/OP, mode, SP, OP, tuning
hysys_num               converts HYSYS values to MATLAB numbers
demo_loop               simulated loop with the same interface, plant_hmi('demo') runs without HYSYS
```
The HMI only uses a small loop interface (read, set mode, set SP, set OP, read/write tuning), so
another plant, another simulator or an AI agent can be connected without changing the HMI.
Acquisition runs on a MATLAB timer, so the interface stays responsive and no Ctrl+C is needed.

Optional settings at the top of the file: `LOOPS` (list controller names to skip the automatic
search) and `PLOT_WINDOW` (length of the plotted time window).

## Future AI applications
* **System identification:** step-test CSV files → first-order-plus-dead-time or neural-network models.
* **Automatic tuning:** identified models → IMC or relay tuning written back through the tuning interface;
  reinforcement-learning tuning based on closed-loop performance.
* **Supervisory AI control:** an RL or MPC agent reads all PV/SP/OP and writes setpoints while the PID
  layer keeps the plant stable.
* **Soft sensors and fault detection:** logged data train inferential models and PCA/CVA monitors
  (Activity 1) whose alarms can be shown in the HMI.
* **Operator assistance:** anomaly alerts, recommended setpoints and what-if runs on the model.
