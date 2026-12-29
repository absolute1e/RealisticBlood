# What code the main loop of the Lua machine ran in while "Load" measured, and how the long frames fall on it: loop.py CONSOLE_LOG PAUSES_LOG COMPILATIONS
# COMPILATIONS: jfr print --events jdk.Compilation of the recording (when each compilation began and how long it took).
import re,sys,datetime,collections
utc=lambda s: datetime.datetime.fromisoformat(s+'+00:00').timestamp()*1000
frames=[]; marks={}
for l in open(sys.argv[1],encoding='utf-8',errors='replace'):
    m=re.search(r'LOAD LONG FRAME clock (\d+), (.*?) \+([\d.]+) s: (\d+) ms, mod (\d+) .*control (\d+)',l)
    if m: frames.append((int(m[1]),m[2],float(m[3]),int(m[4]),int(m[5]),int(m[6])))
    m=re.search(r'LOAD begins .* clock (\d+)',l)
    if m: begin=int(m[1])
end=max(f[0] for f in frames)+1000
end=max(end,begin+93000)
ev=[]
for l in open(sys.argv[2],encoding='utf-8',errors='replace'):
    m=re.match(r'\[(\d{4}-\d\d-\d\dT[\d:.]+)[+-]\d{4}\]\[\s*[\d.]+s\]\s*(\d+)\s+(.*?)KahluaThread::luaMainloop (.*)',l)
    if not m: continue
    mm=re.search(r'([1-4])\s+se\.krka\.',l); level=int(mm[1]) if mm else 0
    osr='%' in m[3] or '@' in m[4]
    ev.append((utc(m[1]),int(m[2]),level,osr,'out' if 'made not entrant' in m[4] else 'in',m[4].split('made not entrant')[-1].strip(': ') if 'made not' in m[4] else ''))
took={}
t=None
for l in open(sys.argv[3],encoding='utf-8',errors='replace'):
    if l.startswith('jdk.Compilation'): t={}
    m=re.match(r'\s+(duration|compileId|method) = (.*)',l)
    if m and t is not None: t[m[1]]=m[2]
    if l.startswith('}') and t and 'luaMainloop' in t.get('method',''):
        d=re.match(r'([\d.]+) (us|ms|s)',t['duration']); took[int(t['compileId'].replace(',',''))]=float(d[1])*{'us':.001,'ms':1,'s':1000}[d[2]]
print('luaMainloop: C2 began %d, thrown away of C2 %d (whole record)'%(sum(e[2]==4 and e[4]=='in' for e in ev),sum(e[2]==4 and e[4]=='out' for e in ev)))
print('of them while it measured:')
for e in ev:
    if begin-2000<=e[0]<=end: print('  %+7.2f s  id %d level %d%s %s %s'%((e[0]-begin)/1000,e[1],e[2],' loop' if e[3] else '',e[4],e[5] or ('%.0f ms'%took[e[1]] if e[1] in took else '')))
# intervals with finished C2 code of the whole method
have=[]; at={}
for e in sorted(ev):
    if e[2]!=4 or e[3]: continue
    if e[4]=='in': at[e[1]]=e[0]+took.get(e[1],200)
    elif e[1] in at: have.append((at.pop(e[1]),e[0]))
have+=[(a,end) for a in at.values()]
without=0; step=5
def fast(t): return any(a<=t<=b for a,b in have)
n=0
for t in range(int(begin),int(end),step):
    n+=1; without+=not fast(t)
share=100*without/n
big=[f for f in frames if f[5]>=f[3]/2 or f[4]>=f[3]/2]          # most of it in Lua
slow=[f for f in big if any(not fast(f[0]-k) for k in range(0,f[3]+1,5))]
print('without fast code of the main loop: %.1f s of %.0f s (%.1f %%)'%(without*step/1000,(end-begin)/1000,share))
print('long frames with most of the time in Lua: %d, of them while there was no fast code: %d'%(len(big),len(slow)))
print('other long frames: %d'%(len(frames)-len(big)))
print('Lua ones beside it:',', '.join('%s +%.1f %d ms'%(f[1],f[2],f[3]) for f in big if f not in slow)[:900])
