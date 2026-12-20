# Are several small experts better than one general model? See docs/benchmarks.md.
#
#   pip install sacrebleu
#   MODELS=models python3 tools/experts/fields.py gemma qwen2b coder math translate
#   MODELS=models python3 tools/experts/jobs.py
#   MODELS=models python3 tools/experts/votes.py
#   MODELS=models python3 tools/experts/phones.py
# team.py and bengali.py ask a real flock instead.
#
# Needs llama-server and a Mac: the code that models write runs in sandbox-exec,
# without network and without writing files. fields.py also needs eng.txt, ben.txt and
# spa.txt from https://github.com/MicrosoftTranslator/NTREX in the current folder.
import json,os,re,subprocess,sys,time,urllib.request
from sacrebleu.metrics import CHRF
# The folder with the model files below.
M=os.environ.get('MODELS','models').rstrip('/')+'/'
FILES={'gemma':'gemma-4-E2B-it-Q4_K_M.gguf','qwen2b':'Qwen3.5-2B-Q4_K_M.gguf','qwen08':'Qwen3.5-0.8B-Q4_K_M.gguf','coder':'Qwen2.5-Coder-1.5B-Q4_K_M.gguf','math':'Qwen2.5-Math-1.5B-Q4_K_M.gguf','translate':'TranslateGemma-4B-Q4_K_M.gguf'}
PORT={k:8101+i for i,k in enumerate(FILES)}; P=[]
def start(names):
    for n in names:
        P.append(subprocess.Popen(['llama-server','-m',M+FILES[n],'--port',str(PORT[n]),'-c','4096','-np','1','--reasoning','off','--no-webui'],stdout=open(f'{n}.log','w'),stderr=subprocess.STDOUT))
    for n in names:
        for _ in range(120):
            try: urllib.request.urlopen(f'http://127.0.0.1:{PORT[n]}/health',timeout=1); break
            except Exception: time.sleep(1)
def stop():
    for p in P: p.terminate()
    for p in P: p.wait()
USE={}
def post(n,path,body):
    t=time.time(); r=json.load(urllib.request.urlopen(urllib.request.Request(f'http://127.0.0.1:{PORT[n]}{path}',json.dumps(body).encode(),{'content-type':'application/json'}),timeout=180)); r['_s']=time.time()-t; return r
last=[0.0]
def chat(n,user,system='You are a helpful assistant.',max_tokens=700,temp=0.3,seed=1):
    r=post(n,'/v1/chat/completions',{'messages':[{'role':'system','content':system},{'role':'user','content':user}],'max_tokens':max_tokens,'temperature':temp,'seed':seed}); last[0]=r['_s']; return (r['choices'][0]['message']['content'] or '').strip()
LANG={'bn':'Bengali','es':'Spanish','de':'German'}
def translate(n,text,to,seed=1):
    if n=='translate':
        L=LANG[to]; p=(f'<start_of_turn>user\nYou are a professional English (en) to {L} ({to}) translator. Your goal is to accurately convey the meaning and nuances of the original English text while adhering to {L} grammar, vocabulary, and cultural sensitivities.\nProduce only the {L} translation, without any additional explanations or commentary. Please translate the following English text into {L}:\n\n\n{text}<end_of_turn>\n<start_of_turn>model\n')
        r=post(n,'/completion',{'prompt':p,'n_predict':400,'temperature':0,'seed':seed,'stop':['<end_of_turn>']}); last[0]=r['_s']; return r['content'].strip()
    return chat(n,f'Translate this into {LANG[to]}. Reply only with the translation.\n\n{text}',temp=0,max_tokens=400,seed=seed)
def code_of(t):
    b=re.findall(r'```(?:python)?\s*\n(.*?)```',t,re.S); return max(b,key=len) if b else t
BOX='(version 1)(allow default)(deny network*)(deny file-write*)(allow file-write* (literal "/dev/null"))'
def passes(code,name,cases):
    """cases: (args, wanted). Runs without network and without writing files."""
    prog=code+'\nimport json,sys\n_o=[]\nfor _a in json.loads(sys.argv[1]):\n try: _o.append(_f(*_a))\n except Exception as e: _o.append("ERR "+repr(e))\nsys.stdout=sys.__stdout__\nprint("@@"+json.dumps(_o))'.replace('_f(',name+'(')
    try: r=subprocess.run(['sandbox-exec','-p',BOX,sys.executable,'-I','-c',prog,json.dumps([a for a,_ in cases])],capture_output=True,text=True,timeout=8)
    except subprocess.TimeoutExpired: return False
    m=re.search(r'@@(.*)',r.stdout)
    if not m: return False
    try: got=json.loads(m[1])
    except Exception: return False
    want=json.loads(json.dumps([w for _,w in cases]))
    def eq(x,y): return abs(x-y)<0.011 if isinstance(x,(int,float)) and isinstance(y,(int,float)) and not isinstance(y,bool) else x==y
    return len(got)==len(want) and all(eq(g,w) for g,w in zip(got,want))
BN=str.maketrans('০১২৩৪৫৬৭৮৯','0123456789')
def numbers(t): return [float(x) for x in re.findall(r'\d+(?:\.\d+)?',re.sub(r'(?<=\d),(?=\d\d)','',t.translate(BN)))]
def final_number(t):
    b=re.findall(r'\\boxed\{([^}]*)\}',t)
    if b and numbers(b[-1]): return numbers(b[-1])[0]
    m=re.findall(r'ANSWER:?\**:?\s*(.*)',t)
    if m and numbers(m[-1]): return numbers(m[-1])[0]
    n=numbers(t); return n[-1] if n else None
chrf=CHRF()
def same(a,b): return chrf.sentence_score(a,[b]).score
def ask_math(n,q,seed=1): 
    if n=='math': return chat(n,q,system='Please reason step by step, and put your final answer within \\boxed{}.',seed=seed)
    return chat(n,q+'\n\nThink step by step. End with a line "ANSWER: " and only the number.',seed=seed)
def ask_code(n,sig,doc,seed=1): return chat(n,f'Write a Python function `{sig}`.\n\n{doc}\n\nReply only with one Python code block. It must contain the complete function and no examples.',seed=seed)
