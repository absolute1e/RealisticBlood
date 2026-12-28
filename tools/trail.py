# Draws blood that runs down a wall, one pixel of the picture for one pixel of the map (a floor level is 192 high): a run is only a few pixels
# wide, and a larger picture made smaller by the game would flicker and get lost. In colour and multiplied by its strength, like turned.py.
# Usage: trail.py RB_Turned.lua OUT_FOLDER
#   above: 12 trails next to each other, each in 6 frames (wet after 0, 3, 6, 9, 12 of 15 steps of drying, then dry). They stand on the floor: the
#   lower end is the foot of the wall, where the blood gathers. below: 12 drops with a tail, the moving front of a run.
import numpy as np, sys, re, os
from PIL import Image
S=6; W,H,HW,HH=11,194,13,30; SHAPES=12
lua=open(sys.argv[1],encoding='utf-8').read(); hard=re.search(r'hard = \{(.*)\},',lua).group(1)
col={n:np.array(list(map(float,v.split(',')))) for n,v in re.findall(r'(\w+) = \{([^}]*)\}',hard)}
col['wet']*=.76; col['dry']*=.9      # blood is dark where it is thick, like in the marks next to it
def smooth(x): x=np.clip(x,0,1); return x*x*(3-2*x)
def wave(rng,n,knots): return np.interp(np.arange(n)/n*(knots-1),np.arange(knots),rng.normal(size=knots))
def down(a): h,w=a.shape; return a.reshape(h//S,S,w//S,S).mean((1,3))
out=np.zeros((256,1024,4))
def put(x,y,a,c):
    a=np.round(a*51)/51; out[y:y+a.shape[0],x:x+a.shape[1]]=np.dstack([c[i]*a for i in range(3)]+[a])*255
for k in range(SHAPES):
    rng=np.random.default_rng(900+k); n=H*S; y=np.arange(n)/S; x=(np.arange(W*S)+.5)/S-W/2
    # it wanders a little, is thin, thicker here and there, and widens at the foot
    c=np.convolve(wave(rng,n,14)*.75,np.ones(40)/40,'same'); half=1.15+rng.uniform(0,.35)+np.convolve(np.abs(wave(rng,n,34))*.42,np.ones(12)/12,'same')
    for _ in range(int(rng.integers(2,5))): b=rng.uniform(20,H-20); half+=rng.uniform(.4,1.0)*np.exp(-((y-b)/rng.uniform(1.5,3.5))**2)
    half+=1.5*smooth((y-(H-7))/7)
    d=half[:,None]-np.abs(x[None,:]-c[:,None])                       # pixels from the edge inwards
    A=smooth(d*1.1+.5); grain=wave(rng,n,90)[:,None]*.16
    for j,f in enumerate((0,3,6,9,12)):
        t=f/15; put(k*(W+1)*6+j*(W+1),0,down(A*.96*smooth((d/2.2+.25+grain-t*1.15)/.3+(1 if f==0 else 0))),col['wet']*(1-.12*t))
    put(k*(W+1)*6+5*(W+1),0,down(A*.86),col['dry'])
    Y=(np.arange(HH*S)+.5)/S; X=(np.arange(HW*S)+.5)/S-HW/2; r=rng.uniform(2.6,3.3); m=HH-1.6-r*1.25
    tail=1.2+(r-1.2)*smooth((Y-4)/(m-4))**1.7; body=np.where(Y<m,tail,r*np.sqrt(np.clip(1-((Y-m)/(r*1.25))**2,0,1)))
    put(k*(HW+1),H+2,down(smooth((body[:,None]-np.abs(X[None,:]))*1.1+.5)*.97*(body[:,None]>.05)),col['wet'])
p=os.path.join(sys.argv[2],'RB_trail.png'); Image.fromarray(out.round().astype(np.uint8)).save(p,optimize=True); print(p,os.path.getsize(p)//1024,'KB')
