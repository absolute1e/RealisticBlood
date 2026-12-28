# Draws what a string of blood in the air is put together from. The string itself, how it bends and where it tears, is worked out by the mod (RB_Render).
# 16 cells of 32 x 16: 0-1 a strip with soft sides, of which the mod uses the middle; 2-3 the
# drops it tears into; 4-15 short splashes, thin behind and round in front (right).
# Usage: strand.py OUT_FOLDER
import numpy as np, sys, os
from PIL import Image
S=8; W,H=32,16
def smooth(x): x=np.clip(x,0,1); return x*x*(3-2*x)
out=np.zeros((64,128,4),np.uint8)
y,x=np.mgrid[0:H*S,0:W*S]; X=(x+.5)/S; Y=(y+.5)/S-H/2
for k in range(16):
    rng=np.random.default_rng(1200+k)
    if k in(2,3): r=rng.uniform(5.6,6.4); d=(1-np.sqrt(((X-W/2+rng.uniform(-1,1))/(W/2-2.5))**2+(Y/r)**2))*r; A=smooth(d/1.8+.4)
    elif k<2: d=5-np.abs(Y); ends=smooth(np.minimum(X-1,W-1-X)/3); A=smooth(d/2.2+.5)*ends
    else:
        t=np.clip((X-2)/(W-5),0,1); r=rng.uniform(4.2,5.2); tail=rng.uniform(.9,1.7); p=rng.uniform(1.3,2.4)
        half=tail+(r-tail)*t**p; c=np.sin(t*rng.uniform(2,4.5)+rng.uniform(0,6.3))*rng.uniform(0,1.1)*(1-t); hx=W-3-r
        body=half-np.abs(Y-c); head=r-np.hypot(X-hx,Y); d=np.where(X>hx,head,np.minimum(body,(X-1.5)*1.2)); A=smooth(d/1.8+.5)
    L=.62+.38*np.clip(1-d/3.2,0,1)          # dark where it is thick
    a=A.reshape(H,S,W,S).mean((1,3)); l=(A*L).reshape(H,S,W,S).mean((1,3))/np.maximum(a,1e-3); l=np.where(a>.01,l,.9); a[0]=a[-1]=0; a[:,0]=a[:,-1]=0
    out[(k//4)*H:(k//4+1)*H,(k%4)*W:(k%4+1)*W]=np.dstack([l*255]*3+[a*255]).round()
p=os.path.join(sys.argv[1],'RB_strand.png'); Image.fromarray(out).save(p,optimize=True); print(p,os.path.getsize(p),'bytes')
