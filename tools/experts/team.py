# The same whole jobs, done by a real flock: `smolflock team` splits them, finds the
# experts and checks their answers.
#
#   python3 tools/experts/team.py smolflock team --json --peer 127.0.0.1:48001 ...
import collections,json,subprocess,sys
import tasks
from lib import code_of,final_number,numbers,passes,same
from jobs import fmt,job_text
def grade(cmd,J,rounds,out):
    c=collections.Counter(); secs=[]
    for i,j in enumerate(J):
        for s in range(rounds):
            r=subprocess.run(cmd+[job_text(j)],capture_output=True,text=True); d=json.loads(r.stdout)
            by={}
            for st,re_ in zip(d['steps'],d['results']): by.setdefault(st['ability'],re_)
            plan='>'.join(x['ability'] for x in d['steps'])
            x=by.get('math',{}).get('result'); x=final_number(x) if x else None
            code=code_of(by.get('code',{}).get('text','')); msg=by.get('translate',{}).get('text','').split('\n')[0]
            ga=x is not None and abs(x-j['answer'])<0.011
            gc=passes(code,j['fn'].split('(')[0],[([u],v) for u,v in j['tests']])
            sc=same(msg,j['bn'].replace('{x}',fmt(j['answer']))) if msg else 0
            gm=sc>=40 and any(abs(z-j['answer'])<0.011 for z in numbers(msg))
            flagged=sum(q['outcome']!='passed' for q in d['results'])
            c.update(n=1,plan=plan=='math>code>translate',number=ga,code=gc,message=gm,all=ga and gc and gm,flagged=flagged>0); secs.append(d['seconds'])
            out.write(json.dumps(dict(job=i,round=s,ga=bool(ga),gc=gc,gm=bool(gm),want=j['answer'],x=x,chrf=sc,**d),ensure_ascii=False)+'\n'); out.flush()
    print(dict(c),f'{sum(secs)/len(secs):.1f} s per job',flush=True)
if __name__=='__main__': grade(sys.argv[1:],tasks.jobs(),2,open('team.jsonl','w'))
