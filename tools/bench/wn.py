# The splashes of wn.lua: how much of each can be seen, compared with the same picture when nothing hides it, and whether it is whole at the joint. wn.py OUT.png
import sys,numpy as np,comp4
from PIL import Image
NAMES=('wall-wall','wall-window','window-wall','wall-door','inner corner','outer corner','on the glass','empty window'); ims=[]; bad=0
def red(im): a=np.asarray(im).astype(float); return np.clip((a[...,0]-(a[...,1]+a[...,2])/2),0,None)
for n in range(1,9):
    k=dict(size=(200,190),scale=1,center=(98.6,96.7),actors=False); q='shots/wn_%d.txt'%n; im=comp4.render(q,**k); ims.append(im)
    L=open(q).read().split('\n'); none=[l for l in L if not l.startswith('Y')]; open('shots/wn_0.txt','w').write('\n'.join(none)); clean=comp4.render('shots/wn_0.txt',**k)
    a=np.abs(np.asarray(im).astype(float)-np.asarray(clean).astype(float)).sum(-1)
    # the same with nothing in the way: every piece is drawn, wherever it is
    full=comp4.render(q,depth=False,**k); b=np.abs(np.asarray(full).astype(float)-np.asarray(clean).astype(float)).sum(-1)
    seen=(a>25)&(b>60); lost=1-seen.sum()/max(1,(b>60).sum()); print('%-13s blood %5d pixels, hidden by the wall %4.1f%%'%(NAMES[n-1],(a>40).sum(),lost*100)); bad+=lost>.04
r=Image.new('RGB',(800,380)); [r.paste(im,(200*(i%4),190*(i//4))) for i,im in enumerate(ims)]; r.resize((1600,760),Image.BICUBIC).save(sys.argv[1]); print('ok   nothing is hidden' if not bad else 'FAIL a part of the blood is hidden')
