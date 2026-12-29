# Did Java take new memory from Windows in the long frames? pages.py CONSOLE_LOG PAGES [hours from UTC]
# PAGES: jfr print --events jdk.ZPageAllocation (those that took a millisecond and more: that is what the settings "profile" keep)
import re,sys,datetime,collections,bisect
zone=float(sys.argv[3]) if len(sys.argv)>3 else 2
frames=[]
for l in open(sys.argv[1],encoding='utf-8',errors='replace'):
    m=re.search(r'LOAD LONG FRAME clock (\d+), (.*?) \+([\d.]+) s: (\d+) ms, mod (\d+) .*control (\d+)',l)
    if m: frames.append((int(m[1]),m[2],float(m[3]),int(m[4]),int(m[5]),int(m[6])))
    m=re.search(r'LOAD begins .* clock (\d+)',l)
    if m: begin=int(m[1])
day=datetime.datetime.fromtimestamp(begin/1000,datetime.timezone.utc)+datetime.timedelta(hours=zone)
num=lambda s: float(s.replace(',','.'))
mb=lambda s: (lambda m: num(m[1])*{'bytes':1/1048576,'kB':1/1024,'MB':1,'GB':1024}[m[2]])(re.match(r'([\d.,]+) (\w+)',s))
ev=[]; e=None
for l in open(sys.argv[2],encoding='utf-8',errors='replace'):
    l=l.lstrip('\ufeff')
    if l.startswith('jdk.ZPageAllocation {'): e={'stack':[]}; continue
    if e is None: continue
    if l.startswith('}'):
        t=datetime.datetime.strptime(e['startTime'].split()[0],'%H:%M:%S.%f').replace(year=day.year,month=day.month,day=day.day,tzinfo=datetime.timezone.utc)-datetime.timedelta(hours=zone)
        d=re.match(r'([\d.,]+) (us|ms|s)',e['duration']); ev.append((t.timestamp()*1000,num(d[1])*{'us':.001,'ms':1,'s':1000}[d[2]],mb(e['committed']),e.get('eventThread','').split('"')[1] if '"' in e.get('eventThread','') else '',e['stack'][:3])); e=None; continue
    m=re.match(r'\s+(\w+) = (.*)',l)
    if m and m[1]!='stackTrace': e[m[1]]=m[2].strip()
    elif '(' in l and ')' in l: e['stack'].append(re.sub(r'\(.*?\)','',l.strip()))
main=[x for x in ev if 'Main' in x[3] and x[0]>begin-150000]
now=[x for x in main if begin<=x[0]<=begin+94000]
print('slow page allocations of the main thread: while waiting %d, while it measured %d, %.0f ms together; longest %.0f ms; new memory from Windows in %d of them, %.0f MB'%(len(main)-len(now),len(now),sum(x[1] for x in now),max([x[1] for x in now] or [0]),sum(x[2]>0 for x in now),sum(x[2] for x in now)))
hit=0; ms=0; lost=0; rows=[]
for f in frames:
    a,b=f[0]-f[3]-1,f[0]+1; w=[x for x in now if x[0]+x[1]>a and x[0]<b]; s=sum(min(x[0]+x[1],b)-max(x[0],a) for x in w)
    lua=f[5]>=f[3]/2 or f[4]>=f[3]/2; rows.append((f,s,lua))
for name,sel in (('most of it in Lua',[r for r in rows if r[2]]),('others',[r for r in rows if not r[2]])):
    if sel: print('  long frames, %s: %d; with a slow page allocation in them %d; it took %.0f of their %d ms'%(name,len(sel),sum(r[1]>=1 for r in sel),sum(r[1] for r in sel),sum(r[0][3] for r in sel)))
total=sum(f[3] for f in frames); n=0; hits=0
for t in range(begin,begin+93000,37):
    n+=1; hits+=any(x[0]+x[1]>t and x[0]<t+33 for x in now)
print('  by chance a window of 33 ms has one: %.1f %%'%(100*hits/n))
print('the longest frames: '+'; '.join('%s +%.1f s %d ms, waiting for memory %.0f'%(f[1],f[2],f[3],s) for f,s,l in sorted(rows,key=lambda r:-r[0][3])[:12]))
c=collections.Counter(int((x[0]-begin)//5000)*5 for x in now); print('by five seconds:',', '.join('+%d: %d'%(k,c[k]) for k in sorted(c)))
print('where:',collections.Counter(x[4][0] if x[4] else '?' for x in now).most_common(5))
