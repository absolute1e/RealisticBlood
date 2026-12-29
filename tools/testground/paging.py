# Lays the long frames of "Load" beside what Windows did with its memory: paging.py CONSOLE_LOG COUNTERS.csv
import re,sys,csv,bisect
rows=[{k:int(v) for k,v in r.items()} for r in csv.DictReader(open(sys.argv[2])) if None not in r.values()]
T=[r['clock'] for r in rows]; frames=[]; marks=[]; begin=None
for l in open(sys.argv[1],encoding='utf-8',errors='replace'):
    m=re.search(r'LOAD LONG FRAME clock (\d+), (.*?) \+([\d.]+) s: (\d+) ms, mod (\d+) .*control (\d+)',l)
    if m: frames.append((int(m[1]),m[2],float(m[3]),int(m[4]),int(m[5]),int(m[6])))
    m=re.search(r'LOAD begins .* clock (\d+)',l)
    if m: begin=int(m[1])
def diff(a,b,k):
    i=max(0,bisect.bisect_right(T,a)-1); j=min(len(T)-1,bisect.bisect_left(T,b)); return rows[j][k]-rows[i][k]
print('rows %d, from %.0f s before "Load" to %.0f s after its begin'%(len(rows),(begin-T[0])/1000,(T[-1]-begin)/1000))
print('     sec |  free MB  game in RAM  given |  from disk MB/s  reads/s | page file disk: reads/s   MB/s  busy ms/s | long frames, ms of them')
def line(a,b):
    s=(b-a)/1000; i=min(len(T)-1,bisect.bisect_left(T,b)); r=rows[i]; f=[x for x in frames if a<x[0]<=b]
    print('%4d-%4d | %8d %12d %6d | %15.1f %8.0f | %23.0f %6.1f %10.0f | %3d %6d'%((a-begin)//1000,(b-begin)//1000,r['avail'],r['ws'],r['priv'],diff(a,b,'input')*4096/1048576/s,diff(a,b,'reads')/s,diff(a,b,'fread')/s,diff(a,b,'fbytes')/1048576/s,diff(a,b,'fms')/s,len(f),sum(x[3] for x in f)))
t=T[0]
while t+15000<begin: line(t,t+15000); t+=15000
for s in range(0,95,3): line(begin+s*1000,begin+(s+3)*1000)
# windows of the long frames against all other windows of the same length
def rate(ws,k): return sum(diff(a,b,k) for a,b in ws)/max(1,sum(b-a for a,b in ws))*1000
end=min(T[-1],begin+94000); lw=[(f[0]-f[3]-60,f[0]+60) for f in frames]; ow=[]; t=begin
while t+150<end:
    if not any(a<t+150 and t<b for a,b in lw): ow.append((t,t+150))
    t+=150
for k,n in (('reads','reads that bring pages back'),('input','pages brought back'),('fread','reads of the disk with the page file')): print('%-40s per second: in the long frames %.0f, else %.0f'%(n,rate(lw,k),rate(ow,k)))
for k in ('reads','fread'):
    hit=sum(diff(a,b,k)>0 for a,b in lw); by=sum(diff(a,b,k)>0 for a,b in ow); print('long frames with such a read beside them (%s): %d of %d; other moments: %d of %d'%(k,hit,len(lw),by,len(ow)))
print('longest:', '; '.join('%s +%.1f s %d ms: %d reads, %d of the page file disk (%d ms)'%(f[1],f[2],f[3],diff(f[0]-f[3]-60,f[0]+60,'reads'),diff(f[0]-f[3]-60,f[0]+60,'fread'),diff(f[0]-f[3]-60,f[0]+60,'fms')) for f in sorted(frames,key=lambda x:-x[3])[:10]))
