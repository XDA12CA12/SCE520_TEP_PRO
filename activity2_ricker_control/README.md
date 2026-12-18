# SCE 520 – Activity 2: Plantwide decentralized control of the Tennessee Eastman process

Reproduction and evaluation of the control structure of
N. L. Ricker, "Decentralized control of the Tennessee Eastman Challenge Process",
*J. Process Control* 6(4), 205–221, 1996, for the plant of Downs & Vogel (1993).

Simulator: Ricker's revised TE code `temexd_mod` with the Simulink model `MultiLoop_mode1.mdl`
(TE Challenge archive, `temexd_mod.zip`).

## 1. The process and the control problem
The TE process makes two liquid products (G, H) from four gaseous feeds (A, C, D, E) with an
inert (B) and a by-product (F). Five units: two-phase exothermic reactor, product condenser,
vapour–liquid separator, recycle compressor and product stripper. The plant is open-loop
unstable (reactor pressure runs away in about 1 h without control), has 41 measurements and
12 manipulated variables, and must hold production rate and product composition (%G) while
keeping reactor pressure below 2895 kPa and levels within limits.

## 2. Controlled, manipulated and disturbance variables

**Manipulated variables (12):** XMV(1) D feed, XMV(2) E feed, XMV(3) A feed, XMV(4) A+C feed,
XMV(5) compressor recycle valve, XMV(6) purge valve, XMV(7) separator liquid flow,
XMV(8) stripper liquid (product) flow, XMV(9) stripper steam valve, XMV(10) reactor cooling
water, XMV(11) condenser cooling water, XMV(12) agitator speed.

**Controlled variables used by Ricker (16 loops + production):** seven flows (XMEAS 1, 2, 3, 4,
10, 14, 17), production rate (XMEAS 17), stripper level (15), separator level (12), reactor
level (8), reactor pressure (7), reactor temperature (9), separator temperature (11),
mol % G in product (40), and two reactor-feed compositions from the analyser:
yA = 100·A/(A+C) and yAC = A+C, with A = XMEAS(23), C = XMEAS(25).

**Disturbances (IDV):** 1 A/C feed ratio (step), 2 B composition (step), 3 D feed temperature
(step), 4 reactor cooling-water temperature (step), 5 condenser cooling-water temperature (step),
6 A feed loss, 7 C header pressure loss, 8 A/B/C feed composition (random), 9 D feed temperature
(random), 10 C feed temperature (random), 11 reactor cooling-water temperature (random),
12 condenser cooling-water temperature (random), 13 reaction kinetics (slow drift),
14 reactor cooling-water valve sticking, 15 condenser cooling-water valve sticking, 16–20 unknown.
Simulated here: IDV(8) (Figs. 9, 13) and IDV(13) (Fig. 13).

## 3. Loop pairings (paper Table 2) and tuning used

| Loop | Controlled variable | Manipulated variable | Gain Kc | Integral time (min) |
|---|---|---|---|---|
| 1 | A feed flow, XMEAS(1) | XMV(3) | 0.01 | 0.001 |
| 2 | D feed flow, XMEAS(2) | XMV(1) | 1.6e-6 | 0.001 |
| 3 | E feed flow, XMEAS(3) | XMV(2) | 1.8e-6 | 0.001 |
| 4 | C feed flow, XMEAS(4) | XMV(4) | 0.003 | 0.001 |
| 5 | Purge flow, XMEAS(10) | XMV(6) | 0.01 | 0.001 |
| 6 | Separator liquid flow, XMEAS(14) | XMV(7) | 4e-4 | 0.001 |
| 7 | Stripper liquid flow, XMEAS(17) | XMV(8) | 4e-4 | 0.001 |
| 8 | Production rate, XMEAS(17) | Production index Fp | **3.2** (paper 2.0) | **120** (paper 400) |
| 9 | Stripper level, XMEAS(15) | Ratio r7 of loop 7 | -2e-4 | 200 |
| 10 | Separator level, XMEAS(12) | Ratio r6 of loop 6 | -1e-3 | 200 |
| 11 | Reactor level, XMEAS(8) | Setpoint of loop 17 | 0.8 | 60 |
| 12 | Reactor pressure, XMEAS(7) | Ratio r5 of loop 5 (purge) | -1e-4 | 20 |
| 13 | Mol % G in product, XMEAS(40) | E_adj → D and E ratios r2, r3 | -0.4 | 100 |
| 14 | yA | Ratio r1 of loop 1 (A feed) | 2e-4 | 60 |
| 15 | yAC | r1 + r4 (A and C feeds) | 3e-4 | 120 |
| 16 | Reactor temperature, XMEAS(9) | XMV(10) reactor coolant | -8 | 7.5 |
| 17 | Separator temperature, XMEAS(11) | XMV(11) condenser coolant | -4 | 15 |
| 18 | Maximum reactor pressure (override) | Production index Fp | not in the model | – |
| 19 | Reactor level override | Recycle valve XMV(5) | not in the model | – |

All controllers are discrete velocity-form PI. XMV(5), XMV(9) and XMV(12) are not used for
regulation (0 %, 0 % and 100 % in Mode 1).

**Key ideas of the structure**
* **Production rate through a production index Fp.** Every flow loop gets the setpoint
  `r_i × Fp`, so one signal moves all feeds, the purge and the liquid flows in ratio. Production is
  set at the feeds (the variables most likely to limit capacity), and inventories are controlled
  in the direction of flow.
* **Ratios as the handles of the slower loops.** Levels, pressure and compositions do not move
  valves directly; they trim the ratios r1…r7.
* **Product quality:** the %G setpoint sets the D/E ratio by feedforward (two quadratic curves),
  and loop 13 trims it by feedback.
* **Chemical inventories:** yA and yAC keep A and C balanced in the reactor feed; reactor
  pressure is held by the purge, which also removes the inert B.
* **Reactor level** is controlled through the separator temperature setpoint (cascade on the
  condenser coolant), reactor temperature directly by the reactor coolant.
* **Setpoint steps** in production and %G are rate-limited inside the model.

![Control structure](control_structure.png)

## 4. Implementation and simulations
All runs are made by one script, **`run_all_figures.m`**, on Ricker's Simulink model
`MultiLoop_mode1.mdl`. The script does not change the original model: it saves a working copy
(`TE_mode1_auto.slx`) in which the setpoint and disturbance constants are replaced by
time-varying inputs, then

1. switches the disturbance off (the shipped model has IDV(8) on),
2. moves the plant to the paper's base case (2705 kPa, reactor level 75 %, 120.4 °C,
   yA 55 %, yAC 59 %) and lets it settle for 100 h,
3. runs every case below from that steady state and saves each figure in the paper's layout.

| Paper figure | Type | Test | Length |
|---|---|---|---|
| 6 | Setpoint change | production −15 % at 2 h | 50 h |
| 7 | Setpoint change | reactor pressure 2705 → 2645 kPa at 2 h | 50 h |
| 8 | Setpoint change | %G 53.8 → 43.8 at 2 h | 50 h |
| 9 | Disturbance + setpoints | IDV(8); at 20 h: 125.5 °C, level 65 %, 2850 kPa; at 30 h: 128.5 °C, level 55 % | 70 h |
| 13 | Disturbances | IDV(8) + IDV(13), with and without composition analysers (composition-loop gains set to 0) | 48 h |

Fig. 12 (maximum production at Mode 3) needs the feed-saturation logic of the paper's
Eqs. (2)–(4), which is missing from the shipped model. The script can add it
(`DO_FIG12 = true`), but this figure is not part of the reported results.

### How to reproduce
1. Keep all files of this folder together (Windows 64-bit; the model needs `temexd_mod.mexw64`).
2. Make this folder the MATLAB current folder, open `run_all_figures.m` and press **Run**.
3. After about 15–40 min the figures `Fig06`–`Fig09` and `Fig13` (PNG and FIG) and all data
   (`all_results.mat`) are in the folder **`results/`**.

`previews/` holds the same cases from an independent re-implementation (the plant C code
compiled outside MATLAB, controllers rebuilt from the block parameters of the .mdl file).
They were used to check the settings and show what each figure should look like.

## 5. Results and comparison with the paper
Values in the "paper" column are read from the paper's figures. "This work" values are from the
runs of the same control structure; the corresponding figures are in `results/` (Simulink) and
`previews/`.

| Case | Paper | This work |
|---|---|---|
| Fig. 6 production | 22.9 → 19.5 m³/h, smooth ramp, no overshoot | 22.8 → 19.4 m³/h, ramp finished by ≈ 14 h |
| Fig. 6 feed valves | D 63 → 54 %, E 54 → 45 %, A+C 61 → 51 % | D 63 → 54 %, E 54 → 45 %, A+C 62 → 52 % |
| Fig. 6 other CVs | pressure, level, %G almost constant | pressure within 2700–2712 kPa, %G within 52–55 |
| Fig. 7 pressure | follows the −60 kPa step with a small overshoot | 2645 kPa reached ≈ 0.8 h after the step, undershoot to ≈ 2625 kPa |
| Fig. 7 purge | %B in purge falls ≈ 2 mol % | falls ≈ 1 mol % (11.8 → 10.7) |
| Fig. 8 %G | ≈ 44 % reached at ≈ 8 h | 44.2 % reached at ≈ 7.5 h |
| Fig. 8 cost | temporary peak ≈ 330 $/h | peak ≈ 343 $/h at 7.7 h |
| Fig. 9 | %G and production held; A feed valve moves over a wide range | %G 51–56, production 22.2–23.7 m³/h, A feed valve 0–67 % |
| Fig. 13 mean cost, standard | 188 $/h | 191 $/h |
| Fig. 13 mean cost, no analysers | 249 $/h | 211 $/h |

The structure holds production and quality through large setpoint changes and random feed
disturbances using PI loops only, which is the paper's main claim. Runs with random
disturbances (Figs. 9, 13) agree in behaviour and size, not line by line, because the random
sequences differ.

## 6. Differences from Ricker's original structure
1. **Simulator:** revised TE code (`temexd_mod`, 2015) instead of the 1993 Fortran code;
   disturbances are inputs and the random-number sequences differ.
2. **Starting point:** the shipped model starts at Ricker's later Mode 1 optimum
   (2800 kPa, 65 %, 122.9 °C) with IDV(8) switched on; the paper's figures start from the
   Downs & Vogel base case. The plant was therefore re-settled at the base case first.
   yA = 55 % and yAC = 59 % were read from the setpoint lines of Fig. 9b.
3. **Tuning of loop 8:** Kc = 3.2, Ti = 120 min in the model against 2.0 and 400 min in Table 2.
   All other gains and integral times equal Table 2.
4. **Sampling:** the %G loop runs at the base sampling period in the model; yA and yAC run every 0.1 h.
5. **Override loops 18 and 19 are not in the model,** and neither is the feed-saturation logic
   (paper Eqs. 2–4). None of Figs. 6–9 and 13 activates them; Figs. 10–12 (maximum production)
   need them and are not reproduced by hand.
6. **Loss of analysers (Fig. 13)** is imitated by setting the three composition-loop gains to zero.

## 7. Limitations and possible improvements
**Limitations of the decentralized PI structure**
* **Constraints are handled by add-on logic.** Valve saturation and the pressure limit need
  overrides and the Fp-limiting rules; without them the plant can lose an inventory loop and shut
  down (seen in the Mode 3 maximum-production test when the D feed valve saturates).
* **Loop interaction and slow composition dynamics.** Levels in the separator and stripper are
  deliberately loosely tuned and wander for hours after a pressure step; the composition loops
  depend on analysers with 6-min and 15-min sampling delays.
* **Fixed tuning for one operating region.** The gains were chosen for the base case; six
  operating modes with very different G/H ratios and throughputs use the same settings.
* **No economic optimisation.** Setpoints (pressure, level, temperature, recycle, steam) are
  chosen offline; the controller does not move them when prices or disturbances change.
* **Dependence on analysers.** Without them cost rises markedly (paper: 188 → 249 $/h).

**Improvements with advanced or intelligent control**
* **Model predictive control as a supervisory layer** on top of the PI loops, moving Fp, the
  ratios and the temperature/pressure setpoints with explicit constraint handling; this replaces
  the override logic. Ricker's own comparison found nonlinear MPC gave little benefit for
  regulation at the base case, so the gain is mainly in constraint handling and mode changes.
* **Real-time or economic optimisation** (RTO / economic MPC) to keep pressure, level and
  temperature setpoints at the cost optimum, or self-optimizing controlled variables
  (Larsson et al., 2001).
* **Gain scheduling or adaptive / fuzzy PI tuning** across the six operating modes.
* **Soft sensors (inferential estimators, neural networks)** for %G and feed composition to
  remove the analyser delay and to keep composition control when an analyser fails.
* **Fault detection linked to control** (Activity 1): the CVA/PCA monitor can trigger fallback
  strategies, e.g. freezing ratios when an analyser fault is detected.
* **Reinforcement learning or neural-network controllers** for the supervisory layer, trained on
  the simulator, with the PI layer kept for stability.

## 8. Files
| File | Purpose |
|---|---|
| `run_all_figures.m` | Runs all cases and saves the figures (the only file you need to run) |
| `MultiLoop_mode1.mdl`, `MultiLoop_mode3.mdl`, `TElib.mdl` | Ricker's Simulink models and controller library |
| `Mode_1_Init.m`, `Mode_3_Init.m`, `Mode1xInitial.mat`, `Mode3xInitial.mat`, `TEplot.m` | Initialisation scripts, initial states, plotting (loaded by the models) |
| `temexd_mod.mexw64`, `temexd_mod.c`, `teprob_mod.h` | Revised TE plant code (compiled for Windows 64-bit, and source) |
| `README_original_TE_archive.txt` | Original notes of the TE code archive |
| `control_structure.png` | Control structure diagram |
| `previews/` | Expected results from the independent re-implementation |
| `results/` | Simulink results, created by `run_all_figures.m` |

## References
* J. J. Downs, E. F. Vogel, *Comput. Chem. Eng.* 17, 245–255, 1993.
* N. L. Ricker, *J. Process Control* 6(4), 205–221, 1996.
* T. Larsson, K. Hestetun, E. Hovland, S. Skogestad, *Ind. Eng. Chem. Res.* 40, 4889–4901, 2001.
