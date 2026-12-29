# FPS and long frames out of the full log of the game (Zomboid/Logs/..._DebugLog.txt), whose lines have a time and the number of a frame, when the counter of the mod was off.
# Frames do not count on in a pause, so a gap can be a pause as well; only what lies between lines that are close together is seen. fulllog.py LOG
import re,sys,datetime,collections
P=[]; what=[]
for l in open(sys.argv[1],encoding='utf-8',errors='replace'):
    m=re.match(r'\[(\d\d-\d\d-\d\d \d\d:\d\d:\d\d\.\d{3})\] (\w+)\s*: (\w+)\s+f:(\d+)(.*)',l)
    if m: P.append((datetime.datetime.strptime(m[1],'%d-%m-%y %H:%M:%S.%f').timestamp(),int(m[4]),m[5].strip()[:110]))
start=max(i for i,p in enumerate(P) if p[1]==0 and i and 'Game Mode' in p[2]); P=P[start:]
t0=P[0][0]; print('in the world %.0f min, frames %d, lines with a time %d'%((P[-1][0]-t0)/60,P[-1][1],len(P)))
clock=lambda t: datetime.datetime.fromtimestamp(t).strftime('%H:%M:%S')
print('FPS by five minutes (pauses pull it down):')
row=[]; b=t0; i=0
while b<P[-1][0]:
    w=[p for p in P if b<=p[0]<b+300]
    if len(w)>1 and w[-1][0]-w[0][0]>30:
        # the best minute of them, which has the least of pauses
        best=0; j=0
        for k in range(len(w)):
            while w[k][0]-w[j][0]>60: j+=1
            d=w[k][0]-w[j][0]
            if d>15: best=max(best,(w[k][1]-w[j][1])/d)
        row.append('%s %.0f (best %.0f)'%(clock(b)[:5],(w[-1][1]-w[0][1])/(w[-1][0]-w[0][0]),best))
    b+=300
print('  '+', '.join(row))
gaps=[]; pairs=0
for a,b in zip(P,P[1:]):
    d,f=b[0]-a[0],b[1]-a[1]
    if 1<=f<=3: pairs+=1
    if 1<=f<=3 and d*1000/f>=60: gaps.append((d*1000,f,a,b))
short=[g for g in gaps if g[0]<3000]; print('pairs of lines one to three frames apart: %d; with 60 ms a frame and more: %d, of them under 3 s: %d'%(pairs,len(gaps),len(short)))
for n,(lo,hi) in {'60-100':(60,100),'100-250':(100,250),'250-1000':(250,1000),'1000-3000':(1000,3000),'longer, a pause or saving':(3000,1e9)}.items(): print('  %-26s %d'%(n,sum(lo<=g[0]<hi for g in gaps)))
print('the longest under 3 s:')
for d,f,a,b in sorted(short,key=lambda g:-g[0])[:14]: print('  %s  %d ms in %d frames | before: %s | after: %s'%(clock(b[0]),d,f,a[2][:70],b[2][:70]))
e=[p for p in P if 'Exception thrown' in p[2]]; print('exceptions by five minutes:',dict(collections.Counter(clock(t0+int((p[0]-t0)//300)*300)[:5] for p in e)))