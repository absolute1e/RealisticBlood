# Lays the long frames of the button "Load" (console log) beside what Java did at the same time (the .log of pauses.ps1): match.py CONSOLE_LOG PAUSES_LOG [ms before a frame]
import re,sys,collections,datetime
frames=[]; heads=[]
for l in open(sys.argv[1],encoding='utf-8',errors='replace'):
    m=re.search(r'LOAD LONG FRAME clock (\d+), (.*?) \+([\d.]+) s: (\d+) ms, mod (\d+) \(([^)]*)\), control (\d+)',l)
    if m: frames.append((int(m[1]),m[2],float(m[3]),int(m[4]),int(m[5]),m[6].strip(),int(m[7])))
    m=re.search(r'LOAD begins \| blood mod (.*?) \|.* clock (\d+)',l)
    if m: heads.append((int(m[2]),m[1]))
events=[]
for l in open(sys.argv[2],encoding='utf-8',errors='replace'):
    m=re.match(r'\[(\d{4}-\d\d-\d\dT[\d:.]+)Z?(?:[+-]\d{4})?\]\s*\[[\d.]+s\]\s*(.*)',l)
    if not m: continue
    t=datetime.datetime.fromisoformat(m[1]+'+00:00').timestamp()*1000; s=m[2]
    if 'made not entrant' in s or 'made not used' in s: k='thrown away'
    elif 'trap_bci' in s: k='deoptimized'
    elif 'Safepoint' in s: k='stop'
    elif re.search(r'Allocation Stall',s): k='allocation stall' if not re.search(r'\b0(\.0+)?\b.*\b0(\.0+)?\b',s) else None
    elif re.search(r'(Garbage Collection|Major Collection|Minor Collection)',s): k='gc'
    elif re.search(r'^\s*\d+\s+[%sb!n ]*\s*[1-4]\s',s) or '::' in s: k='compiled'
    elif re.search(r'[Cc]ode ?[Cc]ache',s): k='code cache'
    else: continue
    if k: events.append((t,k,s))
events.sort(); first,last=(events[0][0],events[-1][0]) if events else (0,0)
print('events in the record:',dict(collections.Counter(e[1] for e in events)),'over %.0f s'%((last-first)/1000))
big=lambda s: 'luaMainloop' in s or 'kahlua' in s
print('of the Lua machine: thrown away %d, compiled %d'%(sum(e[1]=='thrown away' and big(e[2]) for e in events),sum(e[1]=='compiled' and big(e[2]) for e in events)))
stops=[float(m[1])/1e6 for e in events if e[1]=='stop' for m in [re.search(r'Total:\s*(\d+) ns',e[2])] if m]
if stops: print('stops of all threads: %d, longest %.2f ms'%(len(stops),max(stops)))
before=float(sys.argv[3]) if len(sys.argv)>3 else 300
inside=[f for f in frames if first-1000<=f[0]<=last+1000]
print('long frames in this record: %d of %d in the log'%(len(inside),len(frames)))
near=collections.Counter()
for f in inside:
    a,b=f[0]-f[3]-before,f[0]; w=[e for e in events if a<=e[0]<=b]; c=collections.Counter(e[1] for e in w); lua=sum(e[1]=='thrown away' and big(e[2]) for e in w)
    for k in c: near[k]+=1
    print('  %s +%.1f s: %d ms, mod %d (%s), control %d | %s%s'%(f[1],f[2],f[3],f[4],f[5],f[6],', '.join('%s %d'%i for i in c.items()) or 'nothing of Java',' | THE LUA LOOP WAS THROWN AWAY' if lua else ''))
    for e in w:
        if e[1] in('thrown away','allocation stall','code cache') and (big(e[2]) or e[1]!='thrown away'): print('        %+.0f ms %s'%(e[0]-b,e[2][:150]))
# the same by chance: how often such an event falls into any window of that length
if inside and last>first:
    import bisect
    span=before+sum(f[3] for f in inside)/len(inside)
    for k in ('thrown away','compiled','deoptimized','gc'):
        ts=[e[0] for e in events if e[1]==k]
        if not ts: continue
        hit=sum(bisect.bisect_left(ts,t+span)>bisect.bisect_left(ts,t) for t in range(int(first),int(last),250)); n=len(range(int(first),int(last),250))
        print('  %-12s near %d of %d long frames, by chance %.0f %%'%(k,near[k],len(inside),100*hit/n))
names=collections.Counter(re.sub(r'^.*?((?:\w+[.$])+\w+::\S+).*$',r'\1',e[2])[:90] for e in events if e[1]=='thrown away')
print('thrown away most often:',names.most_common(6))
