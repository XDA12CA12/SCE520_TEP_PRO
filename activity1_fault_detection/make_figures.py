"""Tables and figures for the fault-detection results."""
import sys, os, numpy as np, pandas as pd, matplotlib
matplotlib.use('Agg'); import matplotlib.pyplot as plt
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tepfd as F, paper_tables as PT
from run_detection import run

KEYS = ['PCA T2', 'PCA Q', 'DPCA T2', 'DPCA Q', 'CVA Ts2', 'CVA Tr2', 'CVA Q']

def combined(stats_all, cal_stats, members=('PCA Q', 'DPCA Q', 'CVA Tr2'), far=0.01):
    """Generalized detector: alarm if ANY member statistic exceeds its limit.
    Member limits are set at a common percentile so that the union gives `far`
    false-alarm rate on the calibration (normal) run."""
    lo, hi = 0.99, 0.99999
    for _ in range(40):
        q = (lo + hi) / 2
        lims = {k: np.nanquantile(cal_stats[k], q) for k in members}
        u = np.any([np.nan_to_num(cal_stats[k]) > lims[k] for k in members], 0)[3:].mean()
        lo, hi = (q, hi) if u > far else (lo, q)
    out = {}
    for f, st in stats_all.items():
        out[f] = np.any([np.nan_to_num(st[k]) > lims[k] for k in members], 0)
    return out, lims, q

def main(data_dir, out_dir, nf, calib, title):
    df, stats_all, lims = run(data_dir, out_dir, range(1, nf + 1), calib)
    # calibration statistics for the combined detector
    Xtr = F.load(os.path.join(data_dir, 'd00.dat'))
    Xcal = F.load(os.path.join(data_dir, calib or 'd00_te.dat'))
    models = {'PCA': F.PCAMonitor(0).fit(Xtr), 'DPCA': F.PCAMonitor(2).fit(Xtr), 'CVA': F.CVAMonitor(3, 29).fit(Xtr)}
    names = {'PCA': ['T2', 'Q'], 'DPCA': ['T2', 'Q'], 'CVA': ['Ts2', 'Tr2', 'Q']}
    cal = {f'{m} {n}': s for m, M in models.items() for n, s in zip(names[m], M.stats(Xcal))}
    comb, clims, q = combined(stats_all, cal)
    rows = []
    for f, a in comb.items():
        if f == 0:
            rows.append(dict(fault=0, statistic='Combined', FAR=float(a[3:].mean()), DR=np.nan, MDR=np.nan, delay_min=np.nan))
        else:
            e = F.evaluate(a)
            rows.append(dict(fault=f, statistic='Combined', FAR=e['FAR'], DR=e['DR'], MDR=1 - e['DR'],
                             delay_min=np.nan if e['delay_min'] is None else e['delay_min']))
    df = pd.concat([df, pd.DataFrame(rows)], ignore_index=True)
    df.to_csv(os.path.join(out_dir, 'results_long.csv'), index=False)
    keys = KEYS + ['Combined']
    dr = df[df.fault > 0].pivot(index='fault', columns='statistic', values='DR')[keys]
    dl = df[df.fault > 0].pivot(index='fault', columns='statistic', values='delay_min')[keys]
    far0 = df[df.fault == 0].set_index('statistic')['FAR'].reindex(keys)
    farpre = df[df.fault > 0].groupby('statistic')['FAR'].mean().reindex(keys)
    (100 * dr).round(1).to_csv(os.path.join(out_dir, 'table_detection_rate_pct.csv'))
    dl.to_csv(os.path.join(out_dir, 'table_detection_delay_min.csv'))
    pd.DataFrame({'FAR normal test run (%)': 100 * far0, 'FAR pre-fault, mean over faults (%)': 100 * farpre}).round(2).to_csv(
        os.path.join(out_dir, 'table_false_alarm_rate.csv'))
    # ---- figure 1: detection rate per fault
    sel = ['PCA T2', 'PCA Q', 'DPCA Q', 'CVA Tr2', 'Combined']
    fig, ax = plt.subplots(figsize=(11, 4))
    w = 0.16; x = np.arange(1, nf + 1)
    for i, k in enumerate(sel):
        ax.bar(x + (i - 2) * w, 100 * dr[k].values, w, label=k)
    ax.set_xticks(x); ax.set_xlabel('Fault (IDV)'); ax.set_ylabel('Detection rate (%)')
    ax.set_title(f'{title}: detection rate per fault (thresholds at 99% of normal data, FAR ≈ 1%)')
    ax.legend(ncol=5, fontsize=8, loc='upper center', bbox_to_anchor=(0.5, -0.15)); ax.grid(axis='y', alpha=.3); ax.set_ylim(0, 105)
    fig.tight_layout(); fig.savefig(os.path.join(out_dir, 'fig_detection_rate.png'), dpi=130); plt.close(fig)
    # ---- figure 2: monitoring charts
    show = [f for f in (1, 4, 5, 11) if f <= nf]
    fig, axs = plt.subplots(len(show), 3, figsize=(12, 2.4 * len(show)), squeeze=False)
    t = np.arange(1, 961) * 3 / 60
    for r, f in enumerate(show):
        for c, k in enumerate(['PCA T2', 'PCA Q', 'CVA Tr2']):
            a = axs[r][c]; s = stats_all[f][k]
            a.semilogy(t, s, lw=.6); a.axhline(lims[k], color='r', ls='--', lw=1); a.axvline(8, color='k', ls=':', lw=1)
            a.set_title(f'Fault {f} - {k}', fontsize=9); a.tick_params(labelsize=7)
            if r == len(show) - 1: a.set_xlabel('Time (h)', fontsize=8)
    fig.suptitle(f'{title}: monitoring statistics (red = 99% limit, dotted = fault start at 8 h)', fontsize=10)
    fig.tight_layout(); fig.savefig(os.path.join(out_dir, 'fig_monitoring_charts.png'), dpi=130); plt.close(fig)
    print('combined member percentile %.4f' % q)
    print((100 * dr).round(1).to_string()); print(far0.round(3).to_string())
    return dr, dl, far0, farpre

if __name__ == '__main__':
    data_dir, out_dir, nf = sys.argv[1], sys.argv[2], int(sys.argv[3])
    calib = None if sys.argv[4] == '-' else sys.argv[4]
    main(data_dir, out_dir, nf, calib, sys.argv[5])
