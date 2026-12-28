# Mist over the floors of ms.lua: ms.py OUT.png [colours of the old version]. Prints how red the middle of the mist is.
import sys,numpy as np,comp4
from PIL import Image
comp4.COL.update(Wood=(198,152,82),Ceramic=(226,226,220),Carpet=(70,96,150))
ims=[]
for m in('Wood','Tiles','Ceramic','Grass','Carpet','Snow'):
    im=comp4.render('shots/ms_%s.txt'%m,size=(420,300),scale=1.5,center=(100.0,99.2),actors=False); ims.append(im)
    L=[l for l in open('shots/ms_%s.txt'%m)]; q=[l for l in L if not((l.startswith('Y') and('RB_mist' in l or 'RB_haze' in l)))]; open('shots/ms_none.txt','w').writelines(q)
    a=np.asarray(im).astype(float); b=np.asarray(comp4.render('shots/ms_none.txt',size=(420,300),scale=1.5,center=(100.0,99.2),actors=False)).astype(float)
    d=np.abs(a-b).sum(-1); core=d>np.percentile(d[d>12],60); c=a[core].mean(0); g=b[core].mean(0); print('%-8s ground %3d %3d %3d -> mist %3d %3d %3d, green is %2d%% of the red'%((m,)+tuple(g)+tuple(c)+(c[1]/c[0]*100,)))
r=Image.new('RGB',(1260,600)); [r.paste(im,(420*(i%3),300*(i//3))) for i,im in enumerate(ims)]; r.save(sys.argv[1])
