import sys,glob,numpy as np; from comp4 import render
from concurrent.futures import ProcessPoolExecutor
def one(f):
    n=f[len('shots/c_'):-6]; m,l,w=n.split('_'); kw=dict(center=(100.5,100.5),scale=1,size=(260,180)); 
    a,b=[np.asarray(render(f[:-5]+q+'.txt',**kw)).astype(float) for q in 'ab']; e='shots/ce_%s.txt'%n; open(e,'w').write(''.join(x for x in open(f) if x[0] in 'FGO')); z=np.asarray(render(e,**kw)).astype(float)
    k=(np.abs(a-z).sum(2)>25)|(np.abs(b-z).sum(2)>25); d=np.abs(a-b)[k]
    return (m,l,w,k.sum(),a[k].mean(0),b[k].mean(0),d.mean() if k.any() else 0,np.percentile(d,99) if k.any() else 0)
if __name__=='__main__':
    with ProcessPoolExecutor(4) as p: R=list(p.map(one,sorted(glob.glob('shots/c_*_a.txt'))))
    for m,l,w,n,a,b,d,x in R: print('%-9s %-6s %-8s px %5d  before %3.0f %3.0f %3.0f  after %3.0f %3.0f %3.0f  mean difference %.1f, 99%% below %.0f'%(m,l,w,n,*a,*b,d,x))
