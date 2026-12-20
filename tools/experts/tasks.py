import random
# ---------- code: what to write, a right solution, and inputs to compare on
CODE=[
("bus_seats(groups, size)","Groups of people board buses in the given order. Each bus has `size` seats. A group stays together; if it does not fit in the current bus, that bus leaves and the group takes the next one. Return the number of buses used. No group is larger than `size`. An empty list needs 0 buses.",
"def bus_seats(g,s):\n b=0;f=0\n for x in g:\n  if x>f: b+=1;f=s\n  f-=x\n return b",[([],5),([3,3],5),([2,3],5),([1,4,1,4,1],5),([5,5,5],5),([4,1,2,3],5)]),
("longest_calm(temps, limit)","Return the length of the longest run of consecutive days in the list `temps` where the temperature never differs by more than `limit` from the day before. A single day counts as a run of 1. Return 0 for an empty list.",
"def longest_calm(t,l):\n if not t: return 0\n b=c=1\n for a,d in zip(t,t[1:]):\n  c=c+1 if abs(a-d)<=l else 1\n  b=max(b,c)\n return b",[([],1),([5],1),([1,2,3,9,10],1),([1,5,9],3),([3,3,3,3],0),([10,8,6,9,9,9,9],2)]),
("shorten_path(path)","`path` is a Unix path such as '/a/./b/../c/'. Return it simplified: remove '.', resolve '..', collapse repeated slashes, no slash at the end except for the root '/'. '..' at the root stays at the root.",
"def shorten_path(p):\n s=[]\n for x in p.split('/'):\n  if x in('','.'): continue\n  if x=='..':\n   if s: s.pop()\n  else: s.append(x)\n return '/'+'/'.join(s)",[('/a/./b/../c/',),('/',),('/..',),('/a//b',),('/a/b/../../..',),('/x/y/z/..',)]),
("vowel_swap(text)","Reverse only the vowels (a, e, i, o, u, upper or lower case) of `text` and leave all other characters where they are. The letters keep their own case.",
"def vowel_swap(t):\n v=[c for c in t if c in 'aeiouAEIOU'][::-1];i=iter(v)\n return ''.join(next(i) if c in 'aeiouAEIOU' else c for c in t)",[('hello',),('',),('xyz',),('Apple pie',),('EIou',),('programming',)]),
("parking_fee(minutes)","The first 30 minutes are free. After that, every started hour costs 3. The fee is never more than 20 for each started 24 hours. `minutes` is the whole time, and the hours are counted after the first 30 minutes of the whole stay. For a stay longer than 24 hours, each full 24 hours cost 20 and the rest is charged as: every started hour costs 3, at most 20, without free minutes.",
"def parking_fee(m):\n if m<=30: return 0\n d,r=divmod(m,1440)\n if d==0: return min(20,3*(-(-(m-30)//60)))\n return d*20+min(20,3*(-(-r//60)))",[(0,),(30,),(31,),(90,),(91,),(1000,),(1440,),(1441,),(1500,),(3000,)]),
("merge_names(names)","Join a list of names for a sentence: [] gives '', ['A'] gives 'A', two names give 'A and B', three or more give 'A, B and C'. Remove duplicates and keep the first of each.",
"def merge_names(n):\n n=list(dict.fromkeys(n))\n return '' if not n else n[0] if len(n)==1 else ', '.join(n[:-1])+' and '+n[-1]",[([],),(['A'],),(['A','B'],),(['A','B','C'],),(['A','A'],),(['A','B','A','D'],)]),
("second_best(scores)","`scores` is a dict of name to number. Return a sorted list of all names that share the second highest distinct score. Return [] if there is no second distinct score.",
"def second_best(s):\n v=sorted(set(s.values()),reverse=True)\n return sorted(k for k in s if s[k]==v[1]) if len(v)>1 else []",[({},),({'a':1},),({'a':1,'b':1},),({'a':3,'b':2,'c':2},),({'x':5,'y':9,'z':1},)]),
("compress(text)","Run-length encode `text`: each run of the same character becomes the character followed by its length, but runs of length 1 are written without a number. 'aaabcc' gives 'a3bc2'.",
"def compress(t):\n import itertools\n o=''\n for k,g in itertools.groupby(t):\n  n=len(list(g)); o+=k+(str(n) if n>1 else '')\n return o",[('aaabcc',),('',),('abc',),('zzzzzzzzzzzz',),('aab  b',)]),
("spiral(n)","Return an n by n list of lists with the numbers 1 to n*n, written in a clockwise spiral that starts at the top left. n=0 gives [].",
"def spiral(n):\n m=[[0]*n for _ in range(n)];r=c=0;dr,dc=0,1\n for i in range(1,n*n+1):\n  m[r][c]=i;a,b=r+dr,c+dc\n  if not(0<=a<n and 0<=b<n) or m[a][b]: dr,dc=dc,-dr\n  r+=dr;c+=dc\n return m",[(0,),(1,),(2,),(3,),(4,),(5,)]),
("meeting_rooms(times)","`times` is a list of (start, end) pairs. Return the smallest number of rooms so that no two meetings in one room overlap. A meeting may start at the moment another one ends.",
"def meeting_rooms(t):\n e=sorted([(a,1) for a,b in t]+[(b,-1) for a,b in t]);c=m=0\n for _,d in e: c+=d;m=max(m,c)\n return m",[([],),([(1,2)],),([(1,3),(2,4)],),([(1,2),(2,3)],),([(1,9),(2,3),(3,4),(3,5)],),([(5,6),(1,2)],)]),
("roman(n)","Return the Roman numeral for the integer n between 1 and 3999.",
"def roman(n):\n o=''\n for v,s in [(1000,'M'),(900,'CM'),(500,'D'),(400,'CD'),(100,'C'),(90,'XC'),(50,'L'),(40,'XL'),(10,'X'),(9,'IX'),(5,'V'),(4,'IV'),(1,'I')]:\n  o+=s*(n//v);n%=v\n return o",[(1,),(4,),(9,),(1994,),(3999,),(2026,),(444,)]),
("balance(moves, start)","`moves` is a list of strings such as '+50' or '-20'. Apply them to `start` in order, but skip every withdrawal that would make the balance negative. Return (final balance, number of skipped moves).",
"def balance(m,s):\n k=0\n for x in m:\n  v=int(x)\n  if s+v<0: k+=1\n  else: s+=v\n return (s,k)",[([],10),(['+50','-20'],0),(['-5'],3),(['-5','+5','-5'],0),(['-10','-1'],10)]),
("word_ladder_ok(words)","Return True if every word in the list has the same length as the one before and differs from it in exactly one position. Lists with fewer than two words give True.",
"def word_ladder_ok(w):\n return all(len(a)==len(b) and sum(x!=y for x,y in zip(a,b))==1 for a,b in zip(w,w[1:]))",[([],),(['cat'],),(['cat','cot','dot'],),(['cat','cat'],),(['cat','cart'],),(['cat','dog'],)]),
("next_palindrome(n)","Return the smallest integer greater than n that reads the same forwards and backwards. n is at least 0.",
"def next_palindrome(n):\n n+=1\n while str(n)!=str(n)[::-1]: n+=1\n return n",[(0,),(9,),(11,),(99,),(123,),(808,),(1991,)]),
("group_by_digit_sum(numbers)","Return a dict that maps each digit sum to the sorted list of the numbers with this digit sum. All numbers are at least 0.",
"def group_by_digit_sum(n):\n d={}\n for x in n: d.setdefault(sum(map(int,str(x))),[]).append(x)\n return {k:sorted(v) for k,v in d.items()}",[([],),([12,21,3],),([0,10,1],),([99,9,18],)]),
("time_left(now, then)","`now` and `then` are times such as '23:15'. Return the minutes from `now` until the next time the clock shows `then`. If both are the same, return 0.",
"def time_left(a,b):\n f=lambda t:int(t[:2])*60+int(t[3:])\n return (f(b)-f(a))%1440",[('23:15','23:15'),('23:15','00:15'),('08:00','07:59'),('00:00','23:59'),('12:30','13:00')]),
("top_words(text, k)","Return the k most frequent words of `text` in lower case, the most frequent first. Words with the same count are in alphabetical order. Words are separated by anything that is not a letter a-z.",
"def top_words(t,k):\n import re,collections\n c=collections.Counter(re.findall('[a-z]+',t.lower()))\n return sorted(c,key=lambda w:(-c[w],w))[:k]",[('a b a',1),('',3),('The cat. The dog, the END',2),('b a c',2),("x1x2x y",2)]),
("knapsack(items, limit)","`items` is a list of (weight, value). Each item can be taken once. Return the highest total value with a total weight of at most `limit`.",
"def knapsack(i,l):\n b=[0]*(l+1)\n for w,v in i:\n  for c in range(l,w-1,-1): b[c]=max(b[c],b[c-w]+v)\n return b[l]",[([],5),([(1,1)],0),([(2,3),(3,4),(4,5),(5,6)],5),([(5,10),(4,40),(6,30),(3,50)],10),([(3,3),(3,3)],3)]),
("flatten(data)","`data` is a list that can contain numbers and other lists, nested to any depth. Return one flat list with the numbers in order.",
"def flatten(d):\n o=[]\n for x in d: o+=flatten(x) if isinstance(x,list) else [x]\n return o",[([],),([1,[2,[3,[4]]]],),([[],[[]]],),([1,2],),([[1,2],[3]],)]),
("seat_code(row, seat)","Rows are numbered from 1, and become letters like spreadsheet columns: 1 is 'A', 26 is 'Z', 27 is 'AA'. Return the letters followed by the seat number with at least two digits, such as 'AA07'.",
"def seat_code(r,s):\n o=''\n while r: r,m=divmod(r-1,26);o=chr(65+m)+o\n return f'{o}{s:02d}'",[(1,1),(26,9),(27,7),(52,10),(703,100),(28,12)]),
]
# ---------- math: the numbers are drawn, so nobody has seen them
def math(seed=7):
    R=random.Random(seed); r=R.randint; o=[]
    for _ in range(4):
        a,b,c=r(12,40),r(3,9),r(2,6); o.append((f"A farmer has {a} crates with {b} rows of {c} melons each. {r(5,9)*0+a//3} crates fall into the river. How many melons are left?",(a-a//3)*b*c))
        p,d,n=r(4,12)*25,r(1,4)*5,r(2,4); o.append((f"A jacket costs {p} taka. Each week its price goes down by {d} percent of the original price. What does it cost after {n} weeks, in taka?",p-p*d*n/100))
        v,w,t=r(8,15)*5,r(3,7)*5,r(2,6); o.append((f"Two trains leave the same station at the same time in opposite directions, one with {v} km/h and the other with {w} km/h. How many kilometers are they apart after {t} hours and 30 minutes?",(v+w)*(t+.5)))
        x,y=r(21,49),r(5,15); o.append((f"Rina is {x} years old. Her daughter is {y} years younger than half of Rina's age plus {y*2}. How old is the daughter?",x/2+y*2-y))
        m,k,s=r(120,400),r(3,8),r(2,9); o.append((f"A printer prints {k*10} pages per minute, but stops for {s} minutes after every {k*50} pages. How many minutes does it take until page {k*50*3} is printed?",15+2*s))
        g,h=r(3,9),r(12,30); o.append((f"{g} painters need {h*2} hours for a house. How many hours do {g*2} painters need for 3 such houses, if all work at the same speed?",h*3))
        q,u,z=r(30,60),r(2,5),r(1,4); o.append((f"A shop sells {q} pens on Monday, {u} times as many on Tuesday, and on Wednesday {z*10} fewer than on Monday and Tuesday together. How many pens does it sell on the three days?",2*(q+u*q)-z*10))
        l,e=r(8,20),r(3,7); o.append((f"A rectangle is {l} cm long and {e} cm wide. Every side grows by 50 percent. By how many square centimeters does its area grow?",l*1.5*e*1.5-l*e))
    return o
# ---------- whole jobs: every part needs the one before
def jobs():
    R=random.Random(11); o=[]
    T=[("bakery","A box of cakes costs {p} taka. Orders of more than {k} boxes get {d} percent off the whole price. Delivery costs {f} taka.","order_total(boxes)","boxes","the total price for that many boxes, with discount and delivery",lambda n,p,k,d,f:n*p*(1-(d/100 if n>k else 0))+f,
        "Your order costs {x} taka and will arrive on Friday.","আপনার অর্ডারের দাম {x} টাকা এবং এটি শুক্রবার পৌঁছাবে।","How much does an order of {n} boxes cost?"),
       ("school trip","A bus for the school trip costs {p} taka for each started group of {k} children. The museum costs {f} taka per child.","trip_cost(children)","children","the total price of buses and museum for that many children",lambda n,p,k,d,f:-(-n//k)*p+n*f,
        "The school trip costs {x} taka in total. Please pay before Sunday.","স্কুল ভ্রমণের মোট খরচ {x} টাকা। অনুগ্রহ করে রবিবারের আগে পরিশোধ করুন।","What is the total price for {n} children?"),
       ("water tank","A tank holds {p} liters. A pump adds {k} liters per minute, and {d} liters per minute leak out. The tank already holds {f} liters.","minutes_to_fill(tank)","tank","the minutes until a tank that holds `tank` liters is full, with the same pump, leak and first {f} liters",lambda n,p,k,d,f:(n-f)/(k-d),
        "The water tank will be full in {x} minutes. Please do not turn off the pump.","পানির ট্যাংক {x} মিনিটে ভরে যাবে। দয়া করে পাম্প বন্ধ করবেন না।","How many minutes does it take until the tank is full?"),
       ("salary","A driver gets {p} taka per hour. Hours above {k} in a week are paid with {d} percent more. {f} taka are taken off for the uniform.","weekly_pay(hours)","hours","the pay for a week with that many hours",lambda n,p,k,d,f:min(n,k)*p+max(0,n-k)*p*(1+d/100)-f,
        "Your pay for this week is {x} taka. Thank you for your good work.","এই সপ্তাহে আপনার বেতন {x} টাকা। আপনার ভালো কাজের জন্য ধন্যবাদ।","What is the pay for a week with {n} hours?")]
    for i in range(16):
        t=T[i%4]; r=R.randint
        if t[0]=="bakery": p,k,d,f=r(4,12)*50,r(5,12),r(1,5)*10,r(3,9)*20; n=k+r(1,9) if i%8<4 else k-r(0,3); tests=[1,k-1,k,k+1,k+10]
        elif t[0]=="school trip": p,k,d,f=r(10,30)*100,r(20,40),0,r(3,9)*10; n=k*r(2,4)+r(1,15); tests=[1,k-1,k,k+1,k*3]
        elif t[0]=="water tank": k,d,f=r(12,30),r(2,8),r(1,9)*10; n=f+(k-d)*r(15,60); p=n; tests=[f,f+(k-d),f+(k-d)*7,f+(k-d)*100]
        else: p,k,d,f=r(8,20)*10,r(36,44),r(1,3)*25 if r(0,1) else 50,r(1,5)*100; n=k+r(2,12)*2; tests=[10,k-1,k,k+2,k+20]
        v=dict(p=p,k=k,d=d,f=f,n=n); x=t[5](n,p,k,d,f); x=int(x) if x==int(x) else round(x,2)
        o.append(dict(story=t[1].format(**v),ask=t[8].format(**v),fn=t[2],fndoc=t[4].format(**v),answer=x,tests=[(a,t[5](a,p,k,d,f)) for a in tests],en=t[6],bn=t[7]))
    return o
if __name__=='__main__':
    for sig,doc,sol,ins in CODE:
        e={}; exec(sol,e); n=sig.split('(')[0]; print(n,[e[n](*i) for i in ins][:4])
    print(len(math()),math()[:8]); 
    for j in jobs()[:5]: print(j)
