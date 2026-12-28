# Pictures for blood on walls with the fresh blood and the dry layer below it in one: RB_wall_in, RB_wall_out, RB_spot_*, RB_speck_*, RB_run_out. Nothing is drawn here: every
# pixel is what the graphics card gets when it lays the two layers of RB_wall.png (RB_spot, RB_speck, RB_run) over each other in the colours of blood. One call instead of two.
# out: walls outside, where blood is laid with 0.85 of its strength. Two layers with that strength are denser than one, so they need pictures of their own.
# Frames: 0 fresh only; 1 to 14 the fresh blood while it goes, over the dry layer; 15 the dry layer. Usage: faces.py RB_Turned.lua FOLDER_OF_THE_PICTURES
import numpy as np,sys,re,os
from PIL import Image
hard=re.search(r'hard = \{(.*)\},',open(sys.argv[1],encoding='utf-8').read()).group(1); col={n:np.array(list(map(float,v.split(',')))) for n,v in re.findall(r'(\w+) = \{([^}]*)\}',hard)}
P=sys.argv[2]; STRONG=.96
def cells(name,cell,count,small,first):
    src=np.asarray(Image.open(os.path.join(P,'RB_%s.png'%name)).convert('RGBA')).astype(np.float32); w,h=cell; across=src.shape[1]//w
    def at(k): x,y=k%across*w,k//across*h; return slice(y,y+h),slice(x,x+w)
    for place,strength in (('in',1.),('out',.85)):
        if name=='run' and place=='in': continue        # that is RB_tall.png
        out=np.zeros_like(src)
        for s in range(count):
            d=src[at(s+(0 if small else 15)*count)]; dc=d[...,:3]*col['drysmall' if small else 'dry']; da=d[...,3:]/255*STRONG*strength*(.92 if small else 1)
            for k in range(16):
                c=src[at(s+k*count)]; rgb,a=c[...,:3]*col['wet'],c[...,3:]/255*STRONG*strength
                if k==15: rgb,a=dc,da
                elif k:
                    b=da*(first if k==1 else 1); whole=a+b*(1-a); rgb=np.where(whole>0,(rgb*a+dc*b*(1-a))/np.maximum(whole,1e-6),dc); a=whole
                out[at(s+k*count)]=np.concatenate([rgb,a*255],2)
        p=os.path.join(P,'RB_%s_%s.png'%(name,place)); Image.fromarray(out.round().clip(0,255).astype(np.uint8)).save(p,optimize=True); print(p,os.path.getsize(p)//1024,'KB')
# in frame 1 the dry layer is still coming: three quarters of it on the average. Runs only use these pictures when it is there in full
want=sys.argv[3:] or ['wall','spot','speck','run']
if 'wall' in want: cells('wall',(128,128),12,False,.75)
if 'spot' in want: cells('spot',(64,64),24,True,.75)
if 'speck' in want: cells('speck',(128,128),12,True,.75)
if 'run' in want: cells('run',(32,128),8,False,1)
