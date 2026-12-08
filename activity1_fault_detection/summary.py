import sys; import os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np, pandas as pd, paper_tables as PT
keys=['PCA T2','PCA Q','DPCA T2','DPCA Q','CVA Ts2','CVA Tr2','CVA Q']
own=pd.read_csv('results/table_detection_rate_pct.csv',index_col=0)
ben=pd.read_csv('results_benchmark/table_detection_rate_pct.csv',index_col=0)
excl=[3,9,15]
fo=[f for f in range(1,21) if f not in excl]; fb=[f for f in range(1,22) if f not in excl]
pap=pd.DataFrame(100*(1-PT.MDR),index=range(1,22),columns=keys)
rows={'Russell et al. (2000), benchmark data':pap.loc[fb,keys].mean(),
      'This work, benchmark data (same files)':ben.loc[fb,keys].mean(),
      'This work, generated data (IDV 1-20)':own.loc[fo,keys].mean()}
S=pd.DataFrame(rows).T.round(1)
S['Combined']=[np.nan,ben.loc[fb,'Combined'].mean().round(1),own.loc[fo,'Combined'].mean().round(1)]
S.to_csv('results/table_summary_vs_paper.csv'); print(S.to_string())
