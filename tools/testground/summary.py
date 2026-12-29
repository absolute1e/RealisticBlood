# What a console.txt of the test ground says: errors with the line on top, puddles by weapon, calls and time of the mod in the fight and at rest. summary.py LOG
import re,sys,collections
L=open(sys.argv[1],encoding='utf-8',errors='replace').read().split('\n')
print('lines',len(L))
E=collections.Counter(); first={}
for i,l in enumerate(L):
    if re.search(r'(Exception|attempted index|tried to call|Object tried|expected)',l) and not re.match(r'\s+at ',l) and 'overrides' not in l:
        k=re.sub(r'f:\d+|\d\d:\d\d:\d\d','',l).strip()[:170]; E[k]+=1; first.setdefault(k,i+1)
print('--- errors'); 
for k,n in E.most_common(18): print(n,'x line',first[k],k)
print('--- our lines on top of a stack')
T=collections.Counter()
for i in range(1,len(L)):
    if 'MOD:Realistic Blood' in L[i] and 'MOD:' not in L[i-1]: T[re.sub(r'\s+',' ',L[i]).strip()]+=1
for k,n in T.most_common(8): print(n,'x',k)
print('--- puddles')
W=collections.defaultdict(list)
for l in L:
    m=re.search(r'\[RBTEST\] (PUDDLE .*)',l)
    if m:
        a=re.search(r'PUDDLE \d+ (whole|stopped at frame \d+ of 14) after ([\d.]+) s of planned (\d+) \| weapon (\S+) \| wound (\w+), (\w+)',m[1]); b=re.search(r'(none, only blots|taken away).*?(?:weapon (\S+))?',m[1])
        if a: W[a[4],a[5]].append('%s/%s%s'%(a[2],a[3],'' if a[1]=='whole' else ' cut@'+a[1].split()[3]))
        elif 'begins' not in m[1]: W['other',m[1].split(' ',2)[2][:40]].append('1')
for k,v in sorted(W.items()): print(k,len(v),' '.join(v[:14]))
print('--- counter')
S=[]; cur={}
for i,l in enumerate(L):
    m=re.search(r'FPS average (\d+), lowest (\d+), longest frame of the game (\d+)',l)
    if m: cur=dict(line=i+1,fps=int(m[1]),low=int(m[2]),long=int(m[3]))
    m=re.search(r'ms per frame: ([\d.]+) of ([\d.]+), worst frame (\d+) \| logic ([\d.]+), lists ([\d.]+), marks ([\d.]+), puddles ([\d.]+), bodies [\d.]+, particles ([\d.]+)',l)
    if m: cur.update(ms=float(m[1]),worst=int(m[3]),parts=m.groups()[3:])
    m=re.search(r'draw calls per frame: (\d+) \| marks (\d+), puddles (\d+), particles (\d+)',l)
    if m: cur.update(calls=int(m[1]),mk=int(m[2]),pd=int(m[3]),pt=int(m[4]))
    m=re.search(r'\| marks (\d+) of \d+, puddles (\d+), changing (\d+)',l)
    if m: cur.update(marks=int(m[1]),pools=int(m[2]),changing=int(m[3])); S.append(cur); cur={}
S=[s for s in S if 'ms' in s and 'calls' in s]; hit=[i+1 for i,l in enumerate(L) if '[RB] HIT' in l]
fight=[s for s in S if any(s['line']-60<=h<=s['line'] for h in hit) or s['pt']>0]; rest=[s for s in S if s not in fight and s['marks']>20]; empty=[s for s in S if s['marks']==0]
def show(n,a):
    if not a: return print(n,'none')
    av=lambda k:sum(s[k] for s in a)/len(a); print(n,'windows of 5 s: %d | calls %.0f, most %d | ms %.2f, most %.2f | worst frame of the mod %d ms | FPS %.0f, longest frame %d ms'%(len(a),av('calls'),max(s['calls'] for s in a),av('ms'),max(s['ms'] for s in a),max(s['worst'] for s in a),av('fps'),max(s['long'] for s in a)))
show('fight',fight); show('rest ',rest); show('clean',empty)
for s in sorted(S,key=lambda s:-s['worst'])[:4]: print('worst: line',s['line'],s['worst'],'ms, calls',s['calls'],'parts logic lists marks puddles particles',s['parts'])
H=[(int(m[1]),m[2].strip()) for l in L for m in [re.search(r'worst frame of the mod (\d+) ms \((.*?)\)',l)] if m and '[RB] HIT' in l]; print('hits',len(H),'worst frame after a hit: mean %.1f, most %s'%(sum(h[0] for h in H)/max(1,len(H)),max(H) if H else '-'))