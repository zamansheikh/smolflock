# How good is each model in each field?
import json,random,sys
from lib import *
import tasks
who=sys.argv[1:]; start(who); res={}
L={k:open(f'{k}.txt').read().split('\n') for k in ['eng','ben','spa']}
pick=random.Random(5).sample([i for i,l in enumerate(L['eng']) if 60<len(l)<220],60)
try:
  for n in who:
    r=res[n]={}
    if n in ('gemma','qwen2b','qwen08','coder','math'):
      ok=0;t=0;bad=[];tot=0
      for sig,doc,sol,ins in tasks.CODE:
        e={}; exec(sol,e); f=sig.split('(')[0]; cases=[(i,json.loads(json.dumps(e[f](*i)))) for i in ins]; assert passes(sol,f,cases),f
        if n=='math': continue
        for s in (1,2,3):
          a=ask_code(n,sig,doc,s); t+=last[0]; g=passes(code_of(a),f,cases); ok+=g; tot+=1
          if not g: bad.append(f)
      if tot: r['code']=f'{ok}/{tot}'; r['code_s']=round(t/tot,1); r['code_bad']=sorted(set(bad))
    if n in ('gemma','qwen2b','qwen08','math','coder'):
      ok=0;t=0;Q=tasks.math(); 
      for q,w in Q:
        for s in (1,2): a=ask_math(n,q,s); t+=last[0]; x=final_number(a); ok+= x is not None and abs(x-w)<0.011
      r['math']=f'{ok}/{2*len(Q)}'; r['math_s']=round(t/(2*len(Q)),1)
    if n in ('gemma','qwen2b','qwen08','translate'):
      for to,ref,k in (('bn','ben',60),('es','spa',30)):
        h=[];t=0
        for i in pick[:k]: h.append(translate(n,L['eng'][i],to).split('\n')[0]); t+=last[0]
        r[to]=round(chrf.corpus_score(h,[[L[ref][i] for i in pick[:k]]]).score,1); r[to+'_s']=round(t/k,1)
        open(f'out_{n}_{to}.txt','w').write('\n'.join(h))
    print(n,r,flush=True)
finally: stop()
