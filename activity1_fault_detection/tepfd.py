"""PCA / dynamic-PCA fault detection for the Tennessee Eastman process
(after Russell, Chiang & Braatz, 2000)."""
import numpy as np
from scipy import stats

FAULT_START = 160          # test sets: fault introduced after sample 160 (8 h)
N_CONSEC = 6               # consecutive alarms needed to declare a detection (paper)

def load(fn):
    X = np.loadtxt(fn)
    if X.shape[0] == 52 and X.shape[1] != 52:   # original d00.dat is stored transposed
        X = X.T
    return X

def lagged(X, l):
    """Stack each sample with its l previous samples (DPCA data matrix)."""
    if l == 0: return X
    n = X.shape[0]
    return np.hstack([X[l - j: n - j] for j in range(l + 1)])

def parallel_analysis(n, m, n_rep=20, seed=0):
    rng = np.random.default_rng(seed)
    ev = np.zeros(m)
    for _ in range(n_rep):
        R = rng.standard_normal((n, m))
        ev += np.sort(np.linalg.eigvalsh(np.corrcoef(R, rowvar=False)))[::-1]
    return ev / n_rep

class PCAMonitor:
    def __init__(self, lags=0, n_pc=None, alpha=0.01):
        self.l, self.a, self.alpha = lags, n_pc, alpha

    def fit(self, Xtrain):
        Z = lagged(Xtrain, self.l)
        self.mu, self.sd = Z.mean(0), Z.std(0, ddof=1)
        self.sd[self.sd < 1e-12] = 1.0
        Z = (Z - self.mu) / self.sd
        n, m = Z.shape
        U, s, Vt = np.linalg.svd(Z / np.sqrt(n - 1), full_matrices=False)
        lam = s ** 2
        if self.a is None:                      # parallel analysis (Ku et al.; Russell et al.)
            pa = parallel_analysis(n, m)
            self.a = int(np.argmax(lam[:len(pa)] < pa[:len(lam)])) or 1
        a = self.a
        self.P, self.lam = Vt[:a].T, lam[:a]
        # thresholds
        self.T2_lim = a * (n - 1) * (n + 1) / (n * (n - a)) * stats.f.ppf(1 - self.alpha, a, n - a)
        th = [np.sum(lam[a:] ** i) for i in (1, 2, 3)]
        h0 = 1 - 2 * th[0] * th[2] / (3 * th[1] ** 2)
        ca = stats.norm.ppf(1 - self.alpha)
        self.Q_lim = th[0] * (ca * np.sqrt(2 * th[1] * h0 ** 2) / th[0] + 1 + th[1] * h0 * (h0 - 1) / th[0] ** 2) ** (1 / h0)
        self.n_train, self.m = n, m
        return self

    def stats(self, X):
        """T2 and Q for every sample of X (first `lags` samples are NaN)."""
        Z = (lagged(X, self.l) - self.mu) / self.sd
        t = Z @ self.P
        T2 = np.sum(t ** 2 / self.lam, axis=1)
        R = Z - t @ self.P.T
        Q = np.sum(R ** 2, axis=1)
        pad = np.full(self.l, np.nan)
        return np.r_[pad, T2], np.r_[pad, Q]

    def calibrate(self, Xnormal, q=0.99):
        """Empirical thresholds from an independent normal-operation run
        (Russell et al. rescaled thresholds to the 99th percentile of normal data)."""
        T2, Q = self.stats(Xnormal)
        self.T2_lim_cal = np.nanquantile(T2, q)
        self.Q_lim_cal = np.nanquantile(Q, q)
        return self

def first_detection(alarm, start=FAULT_START, k=N_CONSEC):
    """Index of the first alarm that begins a run of k consecutive alarms after the fault."""
    a = np.asarray(alarm[start:], dtype=bool)
    run = 0
    for i, v in enumerate(a):
        run = run + 1 if v else 0
        if run == k:
            return start + i - k + 1
    return None

def evaluate(alarm, start=FAULT_START, sample_min=3.0):
    alarm = np.asarray(alarm, dtype=bool)
    det = first_detection(alarm, start)
    return dict(
        FAR=float(np.mean(alarm[:start])),          # false alarms before the fault
        DR=float(np.mean(alarm[start:])),           # detection rate after the fault
        delay_min=None if det is None else (det - start + 1) * sample_min)

def _inv_sqrt(S, eps=1e-8):
    w, V = np.linalg.eigh(S)
    w = np.maximum(w, eps * w.max())
    return V @ np.diag(w ** -0.5) @ V.T

class CVAMonitor:
    """Canonical variate analysis monitoring (Russell et al. 2000, eqs. 17-25).
    Past vector p_t = [z_{t-1}..z_{t-l}], future f_t = [z_t..z_{t+l-1}]."""
    def __init__(self, lags=2, k=None, alpha=0.01):
        self.l, self.k, self.alpha = lags, k, alpha
    def _past(self, Z):
        l, n = self.l, Z.shape[0]
        return np.hstack([Z[l - j - 1: n - j - 1] for j in range(l)])   # rows t = l..n-1
    def fit(self, Xtrain):
        self.mu, self.sd = Xtrain.mean(0), Xtrain.std(0, ddof=1); self.sd[self.sd < 1e-12] = 1
        Z = (Xtrain - self.mu) / self.sd
        l, n = self.l, Z.shape[0]
        P = self._past(Z)[: n - 2 * l + 1]
        Fm = np.hstack([Z[l + j: n - l + 1 + j] for j in range(l)])
        N = P.shape[0]
        Spp, Sff, Spf = P.T @ P / (N - 1), Fm.T @ Fm / (N - 1), P.T @ Fm / (N - 1)
        Rp = _inv_sqrt(Spp)
        U, s, Vt = np.linalg.svd(Rp @ Spf @ _inv_sqrt(Sff))
        self.J = U.T @ Rp
        if self.k is None:      # keep canonical variates with correlation above a small cut-off
            self.k = int(np.sum(s > 0.5))
        k, q = self.k, self.J.shape[0] - self.k
        self.Jk, self.Jq = self.J[:k], self.J[k:]
        self.Ts_lim = k * (N - 1) * (N + 1) / (N * (N - k)) * stats.f.ppf(1 - self.alpha, k, N - k)
        self.Tr_lim = q * (N - 1) * (N + 1) / (N * (N - q)) * stats.f.ppf(1 - self.alpha, q, N - q)
        return self
    def stats(self, X):
        Z = (X - self.mu) / self.sd
        P = self._past(Z)
        Ts = np.sum((P @ self.Jk.T) ** 2, 1)
        Tr = np.sum((P @ self.Jq.T) ** 2, 1)
        R = P - (P @ self.Jk.T) @ self.Jk
        Q = np.sum(R ** 2, 1)
        pad = np.full(self.l, np.nan)
        return np.r_[pad, Ts], np.r_[pad, Tr], np.r_[pad, Q]
