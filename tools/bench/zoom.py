# Does a thin run flicker when the camera is far away? The game makes a picture smaller by taking single points of it. For many places of the picture
# between the pixels of the screen: in how many rows of the run nothing of it is left. "run" is the picture of versions before 3.2.
import numpy as np
from PIL import Image
T='../../42/media/textures/RB/RB_%s.png'
def bil(a,x,y):
    h,w=a.shape; x=np.clip(x-.5,0,w-1.001); y=np.clip(y-.5,0,h-1.001); i=x.astype(int); j=y.astype(int); f,g=x-i,y-j
    return (a[j,i]*(1-f)+a[j,i+1]*f)*(1-g)+(a[j+1,i]*(1-f)+a[j+1,i+1]*f)*g
def lost(cell,wide,high,zoom,rng):
    h,w=cell.shape; out=[]
    for _ in range(60):
        px,py=rng.random(2); X=np.arange(px,wide/zoom)*zoom/wide*w; Y=np.arange(py,high/zoom)*zoom/high*h
        gx,gy=np.meshgrid(X,Y); out.append((bil(cell,gx,gy).max(1)<.3).mean() if gx.size else 1)
    return np.array(out)
run=np.asarray(Image.open(T%'run'))[...,3]/255.; trail=np.asarray(Image.open(T%'trail'))[...,3]/255.; rng=np.random.default_rng(1); ok=True
for z in(1,1.5,2,2.5):
    a=np.concatenate([lost(run[0:128,k*32:k*32+32],.056*64*2*.5,60,z,rng) for k in range(8)]); b=np.concatenate([lost(trail[60:190,k*72:k*72+11],11,130,z,rng) for k in range(12)])
    print('zoom %.1f: rows lost, before %2.0f%% (worst %3.0f%%), now %2.0f%% (worst %3.0f%%)'%(z,a.mean()*100,a.max()*100,b.mean()*100,b.max()*100)); ok&=b.max()<.6 and b.mean()<.2      # it is torn here and there by itself
print('ok   runs do not flicker far away' if ok else 'FAIL runs flicker far away')
