# Draws blood that runs down a wall, one pixel of the picture for one pixel of the map (a floor level is 192 high): a run is only a few pixels
# wide, and a larger picture made smaller by the game would flicker and get lost. In colour and multiplied by its strength, like turned.py.
# It looks like the drops with a tail in RB_spot.png do on a wall: a blot, and below it a thin, ragged trail that gets thinner.
# Usage: trail.py RB_Turned.lua OUT_FOLDER
#   above: 12 runs next to each other, each in 6 frames (wet after 0, 3, 6, 9, 12 of 15 steps of drying, then dry). They hang from their upper end; what is
#   longer than the wall below is not used. below: 12 drops, the moving front of a run.
import numpy as np, sys, re, os
from PIL import Image
S=8; W,H,HW,HH=11,194,13,30; SHAPES=12
lua=open(sys.argv[1],encoding='utf-8').read(); hard=re.search(r'hard = \{(.*)\},',lua).group(1)
col={n:np.array(list(map(float,v.split(',')))) for n,v in re.findall(r'(\w+) = \{([^}]*)\}',hard)}
def smooth(x): x=np.clip(x,0,1); return x*x*(3-2*x)
def wave(rng,n,knots): return np.interp(np.arange(n)/n*(knots-1),np.arange(knots),rng.normal(size=knots))
def soft(a,k): return np.convolve(a,np.ones(k)/k,'same')
def down(a): h,w=a.shape; return a.reshape(h//S,S,w//S,S).mean((1,3))
out=np.zeros((256,1024,4))
def put(x,y,a,c,l):
    a=np.round(a*51)/51; l=np.where(a>0,l,0); out[y:y+a.shape[0],x:x+a.shape[1]]=np.dstack([c[i]*a*l for i in range(3)]+[a])*255
for k in range(SHAPES):
    rng=np.random.default_rng(1500+k); n=H*S; y=(np.arange(n)+.5)/S; x=(np.arange(W*S)+.5)/S-W/2
    c=soft(wave(rng,n,26)*.8,30); c-=c[:S*6].mean()
    # the blot it comes from
    r=rng.uniform(1.9,2.7); long=rng.uniform(4,7); top=rng.uniform(3,4.5)
    blot=r*np.where(y<top,np.sqrt(np.clip(1-((y-top)/top)**2,0,1)),np.exp(-((y-top)/long)**2))
    # the trail: thinner and thinner, never even
    # each has a thickness of its own, from a hair to a good trickle
    own=(.74,1.28,.9,1.6,.8,1.05,1.42,.85,1.15,.76,1.5,.98)[k]; blot*=.8+.2*own
    thin=own*(.95-.25*smooth(y/110))*(1+.2*soft(wave(rng,n,70),8))
    for _ in range(int(rng.integers(5,9))): b=rng.uniform(14,H); thin+=rng.uniform(.2,.6)*np.exp(-((y-b)/rng.uniform(1.2,3.2))**2)      # beads
    thin=np.maximum(thin,.62)      # it is not torn: no light comes through it
    half=np.maximum(blot,thin*smooth((y-1)/3)); ragged=soft(wave(rng,n,150),4)*.15; left,right=half+ragged,half-soft(wave(rng,n,150),4)*.15
    d=np.minimum(x[None,:]-(c-left)[:,None],(c+right)[:,None]-x[None,:])          # pixels from the edge inwards
    A=smooth(d*1.3+.5); L=down(A*(.80-.22*smooth(d/2)))/np.maximum(down(A),1e-3); grain=wave(rng,n,90)[:,None]*.16
    for j,f in enumerate((0,3,6,9,12)):
        t=f/15; put(k*(W+1)*6+j*(W+1),0,down(A*.97*smooth((d/2.2+.3+grain*.5-t*1.15)/.3+(1 if f==0 else 0))),col['wet'],L)
    put(k*(W+1)*6+5*(W+1),0,down(A*.95),col['dry'],np.full((H,W),.9))
    Y=(np.arange(HH*S)+.5)/S; X=(np.arange(HW*S)+.5)/S-HW/2; r=rng.uniform(1.8,2.3); m=HH-1.6-r*1.3
    tail=.9+(r-.9)*smooth((Y-10)/(m-10))**1.8; body=np.where(Y<m,tail,r*np.sqrt(np.clip(1-((Y-m)/(r*1.3))**2,0,1)))
    D=body[:,None]-np.abs(X[None,:]); B=smooth(D*1.05+.5)*.97*(body[:,None]>.05)*smooth(Y/6)[:,None]
    put(k*(HW+1),H+2,down(B),col['wet'],down(B*(.80-.24*smooth(D/2)))/np.maximum(down(B),1e-3))
p=os.path.join(sys.argv[2],'RB_trail.png'); Image.fromarray(out.round().astype(np.uint8)).save(p,optimize=True); print(p,os.path.getsize(p)//1024,'KB')
