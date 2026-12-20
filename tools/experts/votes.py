# The same jobs with shared notes, and several devices that vote.
import collections,json
import tasks
from lib import *
from jobs import *
def shared(mt,cd,tr,j,s):
    """Everyone sees the whole job and what is already done."""
    a=ask_math(mt,q1(j),s); t1=last[0]; x=final_number(a)
    c=code_of(chat(cd,f"The whole job:\n{job_text(j)}\n\nPart 1 is done. This is how it was calculated:\n{a}\n\nNow do only part 2. Think briefly about special cases, then write one Python code block with the complete function.",seed=s)); t2=last[0]
    m=translate(tr,j['en'].replace('{x}',fmt(x)),'bn',s).split('\n')[0]; t3=last[0]
    return x,c,m,t1+t2+t3,t1+max(t2,t3)
if __name__=='__main__':
  start(['gemma','math','coder','translate','qwen2b']); J=tasks.jobs(); log=open('jobs3.jsonl','w')
  try:
    for name,f in {'Gemma, shared notes':lambda j,s:shared('gemma','gemma','gemma',j,s),'Experts, shared notes':lambda j,s:shared('math','coder','translate',j,s)}.items():
      n=ts=tp=0; c=collections.Counter()
      for i,j in enumerate(J):
        for s in (1,2):
          x,code,msg,t,par=f(j,s); n+=1; ts+=t; tp+=par
          ga=x is not None and abs(x-j['answer'])<0.011; gc=passes(code,j['fn'].split('(')[0],[([u],v) for u,v in j['tests']])
          sc=same(msg,j['bn'].replace('{x}',fmt(j['answer']))) if msg else 0; nb=any(abs(z-j['answer'])<0.011 for z in numbers(msg))
          log.write(json.dumps(dict(sys=name,job=i,seed=s,x=x,want=j['answer'],ga=bool(ga),gc=gc,gm=nb and sc>=40,nb=nb,chrf=sc,msg=msg,code=code),ensure_ascii=False)+'\n'); log.flush()
      print(f'{name}: {ts/n:.1f} s on one device, {tp/n:.1f} s on several',flush=True)
    Q=tasks.math(); V=[]
    for k,(q,w) in enumerate(Q):
      v={m:[final_number(ask_math(m,q,10+s)) for s in range(r)] for m,r in (('gemma',5),('math',5),('qwen2b',1))}; V.append((w,v)); json.dump(V,open('votes.json','w'))
    def ok(x,w): return x is not None and abs(x-w)<0.011
    def vote(l):
      c=collections.Counter(round(x,2) for x in l if x is not None); return c.most_common(1)[0][0] if c else None
    print('single gemma',sum(ok(x,w) for w,v in V for x in v['gemma']),'/',5*len(V)); print('single math expert',sum(ok(x,w) for w,v in V for x in v['math']),'/',5*len(V))
    for nm,g in {'3 x gemma':lambda v:v['gemma'][:3],'5 x gemma':lambda v:v['gemma'],'5 x math expert':lambda v:v['math'],'3 gemma + 2 math':lambda v:v['gemma'][:3]+v['math'][:2],'gemma+math+qwen':lambda v:v['gemma'][:1]+v['math'][:1]+v['qwen2b']}.items(): print('vote',nm,sum(ok(vote(g(v)),w) for w,v in V),'/',len(V),flush=True)
  finally: stop()
