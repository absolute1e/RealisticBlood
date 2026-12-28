# How dense and how large the clouds of cl.lua are: cl.py VERSION (MODDIR: its folder 42). Density: how much of the light of the ground is gone in the middle of the
# cloud, measured on the ground as it is, brightness as the eye sees it. Size: pixels where more than a tenth is gone.
import sys,re,numpy as np,comp4
V=sys.argv[1]; T=(.1,.2,.3,.45,.6); LUM=np.array([.299,.587,.114]); MIST=np.array([.42,.05,.048])*255@LUM
comp4.COL.update(Wood=(198,152,82),Ceramic=(226,226,220))
cache={}
for m in('Grass','Wood','Ceramic','Concrete'):
    dens=np.zeros((10,5)); size=np.zeros((10,5)); hue=np.zeros((10,5))
    for s in range(1,11):
        for k in range(1,6):
            f='shots/cl_%s_%s_%d_%d.txt'%(V,m,s,k); L=open(f).read().split('\n'); keep=[l for l in L if l[:1] in('F','G','O') or l.startswith('Y') and('RB_mist' in l or 'RB_haze' in l)]
            n='shots/cl_tmp_%s.txt'%V; open(n,'w').write('\n'.join(keep)); kw=dict(size=(240,220),scale=1,center=(99.7,98.9),actors=False); a=np.asarray(comp4.render(n,**kw)).astype(float)
            if m not in cache: open(n,'w').write('\n'.join(l for l in keep if l[:1]!='Y')); cache[m]=np.asarray(comp4.render(n,**kw)).astype(float)
            b=cache[m]; d=np.clip((b-a)@LUM/np.maximum(b@LUM-MIST,8),0,1); on=d>.1; size[s-1,k-1]=on.sum()
            if on.sum()>50: core=d>=np.percentile(d[on],75); dens[s-1,k-1]=d[core].mean(); c=a[core].mean(0); hue[s-1,k-1]=c[1]/c[0]
    print('%-4s %-9s density after %s s: %s | most %2.0f%% | size %s | green/red %.0f%%'%(V,m,'/'.join('%.2g'%t for t in T),' '.join('%2.0f%%'%(v*100) for v in dens.mean(0)),dens.max()*100,' '.join('%5.0f'%v for v in size.mean(0)),hue[:,2].mean()*100),flush=True)
