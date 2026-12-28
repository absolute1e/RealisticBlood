# RB_tall.png for the long runs on walls. Nothing is drawn here: it is RB_run.png, the runs of test G, with the colours of blood put in, so that the fresh blood and the dry
# layer below it are one picture and one call. Row 0: fresh; 1 to 14: the fresh blood while it goes, over the dry layer; 15: the dry layer. A short run shows the same as two pictures.
# Usage: tall.py RB_Turned.lua FOLDER_OF_THE_PICTURES
import numpy as np,sys,re,os
from PIL import Image
hard=re.search(r'hard = \{(.*)\},',open(sys.argv[1],encoding='utf-8').read()).group(1); col={n:np.array(list(map(float,v.split(',')))) for n,v in re.findall(r'(\w+) = \{([^}]*)\}',hard)}
P=sys.argv[2]; run=np.asarray(Image.open(os.path.join(P,'RB_run.png')).convert('RGBA')).astype(float); out=np.zeros_like(run); dry=run[15*128:]
for k in range(16):
    c=run[k*128:k*128+128]; w=col['dry' if k==15 else 'wet']; rgb,a=c[...,:3]*w,c[...,3:]/255*.96
    if 0<k<15:
        d,b=dry[...,:3]*col['dry'],dry[...,3:]/255*.96; whole=a+b*(1-a); rgb=np.where(whole>0,(rgb*a+d*b*(1-a))/np.maximum(whole,1e-6),d); a=whole
    out[k*128:k*128+128]=np.concatenate([rgb,a*255],2)
p=os.path.join(P,'RB_tall.png'); Image.fromarray(out.round().clip(0,255).astype(np.uint8)).save(p,optimize=True); print(p,os.path.getsize(p)//1024,'KB')
