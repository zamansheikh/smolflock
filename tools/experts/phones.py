# The same jobs with a general model that fits on a phone.
import collections,json
import tasks
from lib import *
from jobs import *
from votes import shared
start(['qwen2b','math','coder','translate']); J=tasks.jobs(); log=open('jobs4.jsonl','w')
try:
  for name,f in {'Qwen 2B alone':lambda j,s:alone('qwen2b',j,s),'Qwen 2B, shared notes':lambda j,s:shared('qwen2b','qwen2b','qwen2b',j,s)}.items():
    c=collections.Counter();ts=n=0
    for i,j in enumerate(J):
      for s in (1,2):
        x,code,msg,t,par=f(j,s); n+=1; ts+=t
        ga=x is not None and abs(x-j['answer'])<0.011; gc=passes(code,j['fn'].split('(')[0],[([u],v) for u,v in j['tests']])
        sc=same(msg,j['bn'].replace('{x}',fmt(j['answer']))) if msg else 0; gm=sc>=40 and any(abs(z-j['answer'])<0.011 for z in numbers(msg))
        c['n']+=ga;c['c']+=gc;c['m']+=gm;c['all']+=ga and gc and gm
        log.write(json.dumps(dict(sys=name,job=i,seed=s,x=x,want=j['answer'],ga=bool(ga),gc=gc,gm=gm,chrf=sc,msg=msg,code=code),ensure_ascii=False)+'\n'); log.flush()
    print(name,dict(c),n,f'{ts/n:.1f} s',flush=True)
finally: stop()
