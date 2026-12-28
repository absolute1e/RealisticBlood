import sys,numpy as np; from comp4 import render
for k in ('pistol','shotgun','far','bat','axe'):
    r={}
    for t in ('old','new'):
        a=[]
        for s in range(1,5):
            p='shots/am_%s_%s_%d.txt'%(t,k,s); im=np.asarray(render(p,center=(99,100.5),scale=1.4)).astype(float)
            open('e_%s'%t,'w').write(''.join(l for l in open(p) if l[0] in 'FG O')); b=np.asarray(render('e_%s'%t,center=(99,100.5),scale=1.4)).astype(float)
            a.append((np.abs(im-b).sum(2)>40).sum()/(1.4**2))
        r[t]=np.mean(a)
    print(k,'area px: 3.0.0 %d, now %d, ratio %.2f'%(r['old'],r['new'],r['new']/r['old']))
