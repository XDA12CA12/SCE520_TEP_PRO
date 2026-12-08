"""Train on normal data only, test on every fault file, report FAR / detection rate / delay."""
import sys, os, json, numpy as np, pandas as pd
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tepfd as F

def run(data_dir, out_dir, faults, calib_file=None, tag=''):
    os.makedirs(out_dir, exist_ok=True)
    Xtr = F.load(os.path.join(data_dir, 'd00.dat'))
    Xn  = F.load(os.path.join(data_dir, 'd00_te.dat'))
    Xcal = F.load(os.path.join(data_dir, calib_file)) if calib_file else Xn
    models = {'PCA': F.PCAMonitor(lags=0).fit(Xtr),
              'DPCA': F.PCAMonitor(lags=2).fit(Xtr),
              'CVA': F.CVAMonitor(lags=3, k=29).fit(Xtr)}
    names = {'PCA': ['T2', 'Q'], 'DPCA': ['T2', 'Q'], 'CVA': ['Ts2', 'Tr2', 'Q']}
    info = {m: dict(n_components=int(getattr(M, 'a', getattr(M, 'k', 0))), lags=M.l) for m, M in models.items()}
    # thresholds: 99th percentile of an independent normal run (calibration), as in Russell et al.
    lims_theory, lims = {}, {}
    for m, M in models.items():
        S = M.stats(Xcal)
        for nm, s in zip(names[m], S):
            lims[f'{m} {nm}'] = float(np.nanquantile(s, 0.99))
        if m in ('PCA', 'DPCA'):
            lims_theory[f'{m} T2'], lims_theory[f'{m} Q'] = M.T2_lim, M.Q_lim
        else:
            lims_theory['CVA Ts2'], lims_theory['CVA Tr2'] = M.Ts_lim, M.Tr_lim
    stats_all, rows = {}, []
    files = [('d00_te.dat', 0)] + [(f'd{f:02d}_te.dat', f) for f in faults]
    for fn, f in files:
        X = F.load(os.path.join(data_dir, fn))
        st = {}
        for m, M in models.items():
            for nm, s in zip(names[m], M.stats(X)):
                st[f'{m} {nm}'] = s
        stats_all[f] = st
        for key, s in st.items():
            alarm = np.nan_to_num(s) > lims[key]
            if f == 0:
                rows.append(dict(fault=0, statistic=key, FAR=float(np.mean(alarm[F.lagmax:])) if hasattr(F,'lagmax') else float(np.mean(alarm[3:])),
                                 DR=np.nan, MDR=np.nan, delay_min=np.nan,
                                 FAR_theory=float(np.mean(np.nan_to_num(s)[3:] > lims_theory[key])) if key in lims_theory else np.nan))
            else:
                e = F.evaluate(alarm)
                rows.append(dict(fault=f, statistic=key, FAR=e['FAR'], DR=e['DR'], MDR=1 - e['DR'],
                                 delay_min=np.nan if e['delay_min'] is None else e['delay_min'], FAR_theory=np.nan))
    df = pd.DataFrame(rows)
    df.to_csv(os.path.join(out_dir, f'results_long{tag}.csv'), index=False)
    np.savez_compressed(os.path.join(out_dir, f'stats{tag}.npz'),
                        **{f'f{f}__{k}': v for f, st in stats_all.items() for k, v in st.items()},
                        **{f'lim__{k}': v for k, v in lims.items()})
    json.dump(dict(models=info, thresholds=lims, thresholds_theory=lims_theory),
              open(os.path.join(out_dir, f'model_info{tag}.json'), 'w'), indent=1)
    return df, stats_all, lims

if __name__ == '__main__':
    data_dir, out_dir = sys.argv[1], sys.argv[2]
    nf = int(sys.argv[3]); calib = sys.argv[4] if len(sys.argv) > 4 and sys.argv[4] != '-' else None
    tag = sys.argv[5] if len(sys.argv) > 5 else ''
    df, _, _ = run(data_dir, out_dir, range(1, nf + 1), calib, tag)
    piv = df[df.fault > 0].pivot(index='fault', columns='statistic', values='MDR').round(3)
    print(piv.to_string())
    print(df[df.fault == 0][['statistic', 'FAR', 'FAR_theory']].round(3).to_string())
