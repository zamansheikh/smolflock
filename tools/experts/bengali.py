# Bengali word problems: a math expert that does not know Bengali, a general model,
# and a flock that translates for its expert.
#
#   MODELS=models python3 tools/experts/bengali.py smolflock team --json --peer ...
import json,random,subprocess,sys
from lib import ask_math,final_number,start,stop
def problems():
    D=str.maketrans('0123456789','০১২৩৪৫৬৭৮৯'); R=random.Random(17); r=R.randint; Q=[]
    for _ in range(3):
        a,b=r(12,60),r(6,25); Q.append((f'একটা খাতার দাম {a} টাকা। {b}টা খাতার দাম কত?',a*b))
        p,d=r(8,30)*100,r(1,5)*5; Q.append((f'একটা জামার দাম {p} টাকা। দোকানদার {d}% ছাড় দিল। এখন দাম কত?',p*(1-d/100)))
        v,t=r(8,16)*5,r(2,6); Q.append((f'একটা বাস ঘণ্টায় {v} কিলোমিটার বেগে {t} ঘণ্টা ৩০ মিনিট চলল। মোট কত কিলোমিটার গেল?',v*(t+.5)))
        k,m,n=r(40,90),r(5,12),r(3,9); Q.append((f'এক কেজি চালের দাম {k} টাকা। রহিম {m} কেজি চাল আর {n*10} টাকার লবণ কিনল। সে ১০০০ টাকার নোট দিলে কত টাকা ফেরত পাবে?',1000-k*m-n*10))
        x,y,z=r(20,40)*1000,r(5,9)*1000,r(2,5)*1000; Q.append((f'করিমের মাসিক বেতন {x} টাকা। সে বাসা ভাড়া দেয় {y} টাকা আর খাবারে খরচ করে {z} টাকা। ৬ মাসে সে কত টাকা জমাতে পারবে?',6*(x-y-z)))
        w,h=r(8,20),r(5,12); Q.append((f'একটা ঘরের দৈর্ঘ্য {w} ফুট আর প্রস্থ {h} ফুট। প্রতি বর্গফুট টাইলসের দাম ৯০ টাকা হলে মোট খরচ কত?',w*h*90))
    return [(q.translate(D),a) for q,a in Q]
def right(x,a): return x is not None and abs(x-a)<0.011
if __name__=='__main__':
    Q=problems()
    for s in (1,2):
        ok=ans=0
        for q,a in Q:
            d=json.loads(subprocess.run(sys.argv[1:]+[q],capture_output=True,text=True).stdout)
            m=[r for st,r in zip(d['steps'],d['results']) if st['ability'] in('math','general')]
            ok+=bool(m) and right(final_number(m[0].get('result') or m[0]['text']),a); ans+=right(final_number(d['results'][-1]['text']),a)
        print(f'flock, try {s}: calculated {ok}/{len(Q)}, in the last answer {ans}/{len(Q)}',flush=True)
    start(['math','qwen2b'])
    try:
        for n in ('math','qwen2b'): print(n,'alone',sum(right(final_number(ask_math(n,q,s)),a) for q,a in Q for s in (1,2)),'/',2*len(Q),flush=True)
    finally: stop()
