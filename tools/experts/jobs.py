# Whole jobs: one model alone, the same model in steps, and a team of experts.
import json,re,sys
from lib import *
import tasks
def job_text(j): 
    msg=j['en'].replace('{x}','[the result]')
    return f"""{j['story']}

Please do three things:
1. {j['ask']}
2. Write a Python function `{j['fn']}` that returns {j['fndoc']}.
3. Write this message to the customer in Bengali, with the result of part 1 in it: "{msg}\""""
def q1(j): return j['story']+' '+j['ask']
def q2(j): return f"Rules: {j['story']}\n\nThe function returns {j['fndoc']}."
def fmt(x): return str(int(x)) if x is not None and x==int(x) else str(x)
def alone(n,j,s):
    a=chat(n,job_text(j)+'\n\nThink step by step for part 1. Then write exactly:\nANSWER: the number of part 1\na Python code block for part 2\nMESSAGE: the Bengali message for part 3',max_tokens=1400,seed=s); t=last[0]
    m=re.findall(r'MESSAGE:?\**:?\s*(.+)',a,re.S); msg=re.sub(r'```.*','',m[-1],flags=re.S).strip().split('\n')[0] if m else ''
    return final_number(a),code_of(a),msg,t,t
def steps(mt,cd,tr,j,s):
    a=ask_math(mt,q1(j),s); t1=last[0]; x=final_number(a)
    c=code_of(ask_code(cd,j['fn'],q2(j),s)); t2=last[0]
    m=translate(tr,j['en'].replace('{x}',fmt(x)),'bn',s).split('\n')[0]; t3=last[0]
    return x,c,m,t1+t2+t3,max(t1+t3,t2)
PLAN="""You are the manager of a team. Split the job into steps, one per line, and give each step to one expert:
MATH: calculates a number
CODE: writes a Python function
TRANSLATE: translates a text into Bengali
Each expert sees only their own line, so copy every number, rule, function name and sentence they need. Write [RESULT] where a later step needs the number that MATH calculates. Write the text for TRANSLATE in English. Reply only with the lines."""
def planned(man,mt,cd,tr,j,s):
    p=chat(man,job_text(j),system=PLAN,max_tokens=500,seed=s); t0=last[0]; st={}
    for k,v in re.findall(r'^\W*(MATH|CODE|TRANSLATE)\W*:\W*(.+?)(?=^\W*(?:MATH|CODE|TRANSLATE)\W*:|\Z)',p,re.S|re.M): st.setdefault(k,v.strip())
    x=c=None;m='';t1=t2=t3=0
    if 'MATH' in st: x=final_number(ask_math(mt,st['MATH'],s)); t1=last[0]
    if 'CODE' in st: c=code_of(chat(cd,st['CODE']+'\n\nReply only with one Python code block with the complete function.',seed=s)); t2=last[0]
    if 'TRANSLATE' in st:
        t=re.sub(r'\[(?:RESULT|the result)\]',fmt(x),st['TRANSLATE'],flags=re.I); q=re.findall(r'"([^"]{15,})"',t); m=translate(tr,q[0] if q else t,'bn',s).split('\n')[0]; t3=last[0]
    return x,c or '',m,t0+t1+t2+t3,t0+max(t1+t3,t2)
SYS={'Gemma alone':lambda j,s:alone('gemma',j,s),
 'Gemma in steps':lambda j,s:steps('gemma','gemma','gemma',j,s),
 'Experts, steps given':lambda j,s:steps('math','coder','translate',j,s),
 'Gemma plans, Gemma works':lambda j,s:planned('gemma','gemma','gemma','gemma',j,s),
 'Gemma plans, experts work':lambda j,s:planned('gemma','math','coder','translate',j,s)}
if __name__=='__main__':
  start(['gemma','math','coder','translate']); J=tasks.jobs(); log=open('jobs.jsonl','w')
  try:
    for name,f in SYS.items():
      n=a=c=m=w=0;ts=tp=0;cs=0
      for i,j in enumerate(J):
        for s in (1,2):
          x,code,msg,t,par=f(j,s); n+=1; ts+=t; tp+=par
          ga=x is not None and abs(x-j['answer'])<0.011; gc=passes(code,j['fn'].split('(')[0],[([u],v) for u,v in j['tests']])
          sc=same(msg,j['bn'].replace('{x}',fmt(j['answer']))) if msg else 0; gm=sc>=40 and any(abs(z-j['answer'])<0.011 for z in numbers(msg))
          a+=ga;c+=gc;m+=gm;w+=ga and gc and gm;cs+=sc
          log.write(json.dumps(dict(sys=name,job=i,seed=s,x=x,want=j['answer'],ga=bool(ga),gc=gc,gm=gm,chrf=sc,msg=msg,code=code),ensure_ascii=False)+'\n')
      print(f'{name:27} whole job {w}/{n}  number {a}  code {c}  message {m} (chrF {cs/n:.0f})  {ts/n:.1f} s on one device, {tp/n:.1f} s on several',flush=True)
  finally: stop()
