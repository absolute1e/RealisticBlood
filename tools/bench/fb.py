import sys,glob,re,numpy as np; from comp4 import render; from concurrent.futures import ProcessPoolExecutor
kw=dict(center=(99.6,100.5),scale=1,size=(420,300),actors=False)
def one(f):
    a=np.asarray(render(f,**kw)).astype(float); return f,a
if __name__=='__main__':
    V=sys.argv[1]; F=sorted(f.replace(chr(92),'/') for f in glob.glob('shots/f_%s_*.txt'%V)); by={}
    # flying blood is left out: only the parts of the floor and quads on the floor sheets, up to the mark of the air
    for f in F:
        t=open(f).read(); i=t.find('\nO'); open(f+'g','w').write(t[:i+1]); 
    with ProcessPoolExecutor(3) as p:
        for f,a in p.map(one,[f+'g' for f in F],chunksize=4): m=re.match(r'shots/f_\w+?_(\w+)_(\d+)',f); by.setdefault(m[1],[]).append((int(m[2]),a))
    for g in by:
        fr=by[g]; 
        open('shots/fe.txt','w').write(''.join(l for l in open('shots/f_%s_%s_%03d.txt'%(V,g,fr[0][0])) if l[0] in 'FMGOU')); e=np.asarray(render('shots/fe.txt',**kw)).astype(float)
        cov=[]; ch=[]; prev=None
        for n,a in fr:
            blood=np.abs(a-e).sum(2)>40; cov.append(blood.mean()*100)
            ch.append(0 if prev is None else ((prev[1])&~blood).sum()/max(1,prev[1].sum())*100); prev=(a,blood)
        end=cov[-1]; top=max(cov); print('%s %-9s floor under blood %%: %s | most %.1f, at the end %.1f, lost %.1f%% | blood that vanished between two pictures, worst %.1f%%'%(V,g,' '.join('%.1f'%c for c in cov[::3]),top,end,(top-end)/max(top,.01)*100,max(ch)))
