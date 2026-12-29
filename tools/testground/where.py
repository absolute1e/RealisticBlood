# What the main thread was at in the long frames and in the ordinary ones: where.py CONSOLE_LOG SAMPLES CPU [hours from UTC]
# SAMPLES: jfr print --events jdk.ExecutionSample,jdk.NativeMethodSample --stack-depth 12; CPU: jfr print --events jdk.CPULoad,jdk.ThreadCPULoad,jdk.ThreadContextSwitchRate
import re,sys,datetime,collections
zone=float(sys.argv[4]) if len(sys.argv)>4 else 2
frames=[]
for l in open(sys.argv[1],encoding='utf-8',errors='replace'):
    m=re.search(r'LOAD LONG FRAME clock (\d+), (.*?) \+([\d.]+) s: (\d+) ms, mod (\d+) .*control (\d+)',l)
    if m: frames.append((int(m[1]),int(m[4]),int(m[5]),int(m[6]),m[2]))
    m=re.search(r'LOAD begins .* clock (\d+)',l)
    if m: begin=int(m[1])
day=datetime.datetime.fromtimestamp(begin/1000,datetime.timezone.utc)+datetime.timedelta(hours=zone)
def clock(s):
    t=datetime.datetime.strptime(s,'%H:%M:%S.%f').replace(year=day.year,month=day.month,day=day.day,tzinfo=datetime.timezone.utc)
    return (t-datetime.timedelta(hours=zone)).timestamp()*1000
def events(path):
    e=None
    for l in open(path,encoding='utf-8',errors='replace'):
        l=l.lstrip('\ufeff')
        m=re.match(r'jdk\.(\w+) \{',l)
        if m: e={'kind':m[1],'stack':[]}; continue
        if e is None: continue
        if l.startswith('}'): yield e; e=None; continue
        m=re.match(r'\s+(\w+) = (\S+)(.*)',l)
        if m and m[1]!='stackTrace': e[m[1]]=(m[2]+m[3]).strip()
        elif re.match(r'\s+[\w.$<>]+\(.*line:',l) or 'line:' in l: e['stack'].append(l.strip())
both={'long':[],'ordinary':[]}; lua=[f for f in frames if f[3]>=f[1]/2 or f[2]>=f[1]/2]
for e in events(sys.argv[2]):
    if 'MainThread' not in e.get('sampledThread',''): continue
    t=clock(e['startTime'].split()[0])
    if not begin<=t<=begin+93000: continue
    k='long' if any(f[0]-f[1]<=t<=f[0] for f in lua) else 'ordinary'
    both[k].append((t,e))
span=sum(f[1] for f in lua)
print('main thread, samples: %d in the %d long Lua frames (%d ms of them), %d in the others'%(len(both['long']),len(lua),span,len(both['ordinary'])))
for k,v in both.items():
    if not v: continue
    top=collections.Counter(re.sub(r'\(.*?\)','',e['stack'][0]) if e['stack'] else '?' for t,e in v)
    how=collections.Counter(re.sub(r'.*line: \d+\s*','',e['stack'][0]) if e['stack'] else '?' for t,e in v)
    inlua=sum(any('kahlua' in s or 'Kahlua' in s for s in e['stack']) for t,e in v)
    print(' ',k,'in Lua %d %%'%(100*inlua/len(v)),'| state',dict(collections.Counter(e.get('state','') for t,e in v).most_common(3)),'| how',dict(how.most_common(4)))
    for n,c in top.most_common(9): print('      %3d %% %s'%(100*c/len(v),n[:120]))
print('second by second: whole computer, this game, main thread (100 % = all 12), long Lua frames')
sec=collections.defaultdict(dict)
for e in events(sys.argv[3]):
    t=clock(e['startTime'].split()[0]); s=int((t-begin)//1000)
    if not -6<=s<=93: continue
    if e['kind']=='CPULoad': sec[s]['all']=e['machineTotal']; sec[s]['game']=e['jvmUser']+' + '+e['jvmSystem']
    elif e['kind']=='ThreadCPULoad' and 'MainThread' in e.get('eventThread',''): sec[s]['main']=e['user']+' + '+e['system']
    elif e['kind']=='ThreadContextSwitchRate': sec[s]['switch']=e.get('switchRate','')
n=collections.Counter(int((f[0]-begin)//1000) for f in lua)
for s in sorted(set(sec)|set(n)):
    if s<=30 or s%6==0 or n[s]: print('  %+4d s  all %-7s game %-17s main %-17s switches %-12s long %d'%(s,sec[s].get('all','-'),sec[s].get('game','-'),sec[s].get('main','-'),sec[s].get('switch','-'),n[s]))
