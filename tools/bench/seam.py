import numpy as np; from PIL import Image
S={n:np.asarray(Image.open('../../42/media/textures/RB/RB_floor_%d.png'%n)) for n in range(len(__import__('glob').glob('../../42/media/textures/RB/RB_floor_*.png')))}
for f in('seam1','seam2'):
    G={}
    for l in open('shots/%s.txt'%f):
        c=l.split()
        if c[0]!='C': continue
        v=list(map(float,c[2:])); key=(c[1],)+tuple(v[:11]); G.setdefault(key,[]).append(v)
    gaps=dbl=tot=0; alphas=set(); chunks=0
    for key,ps in G.items():
        _,sh,ly,fr,al,s,u,vv,w,h,L,T=key[:12]; w,h,u,vv=int(w),int(h),int(u),int(vv); a=S[int(s)][vv:vv+h,u:u+w,3]>0; cov=np.zeros((h,w),int)
        gy,gx=np.mgrid[0:h,0:w]; X=gx+L+.5; Y=gy+T+.5; ox=np.floor((X/64+Y/32)/2); oy=np.floor((Y/32-X/64)/2); cs=set()
        for p in ps:
            ru,rv,rw,rh,tx,ty,sx,sy=p[11:19]; x0=(tx-ty)*64-64+sx-L; y0=(tx+ty)*32-192+sy-T
            assert abs((ru-u)-x0)<1e-6 and abs((rv-vv)-y0)<1e-6,'picture shifted'
            cov+=(gx>=x0)&(gx<x0+rw)&(gy>=y0)&(gy<y0+rh)&(ox==tx)&(oy==ty); cs.add((tx//8,ty//8))
        gaps+=(a&(cov==0)).sum(); dbl+=(a&(cov>1)).sum(); tot+=a.sum(); alphas.add(round(al,2)); chunks=max(chunks,len(cs))
    print(f,'layers',len(G),'pixels',tot,'gaps',gaps,'drawn twice',dbl,'most chunks under one mark',chunks,'strengths',sorted(alphas)[:8])
# brightness at the edges between tiles for a light that falls off
def corner(x,y,g): return max(0,1-g*np.hypot(x-104,y-104))
for g in(.05,.1,.2):
    worst=0
    for tx in range(100,108):
        for ty in range(100,108):
            c=[corner(tx,ty,g),corner(tx+1,ty,g),corner(tx+1,ty+1,g),corner(tx,ty+1,g)]; n=[corner(tx,ty-1,g),corner(tx+1,ty-1,g),corner(tx+1,ty,g),corner(tx,ty,g)]
            f=lambda c,u,v:(1-u)*(1-v)*c[0]+u*(1-v)*c[1]+u*v*c[2]+(1-u)*v*c[3]
            for q in np.linspace(0,1,9): worst=max(worst,abs(f(c,.5+q/2,q/2)-f(n,q/2,.5+q/2)))
    print('light falls by %d%% per tile: step at an edge at most %.1f%% of the light, %.1f of 255 on fresh blood'%(g*100,worst*100,worst*.37*255))
