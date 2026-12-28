# sq.py old|new OUT place seconds: draws one moment of sq.lua. sq.py join OUT: how far the two versions are apart.
import sys,glob,os,numpy as np
from PIL import Image
v,o=sys.argv[1:3]
if v!='join':
    import comp4
    for p in sys.argv[3].split(','):
        for t in sys.argv[4].split(','):
            comp4.render('shots/sq_%s_%s_%s.txt'%(v,p,t),size=(900,520),scale=1.7,center=(100,97),actors=False).save('%s/sq_%s_%s_%s.png'%(o,v,p,t))
else:
    for f in sorted(glob.glob(o+'/sq_old_*.png')):
        g=f.replace('sq_old','sq_new')
        if not os.path.exists(g): continue
        a,b=[np.asarray(Image.open(x)).astype(float) for x in (f,g)]; d=np.abs(a-b).max(2); blood=(np.abs(a-np.median(a.reshape(-1,3),0)).max(2)>40)
        print(os.path.basename(f)[7:-4].ljust(14),'largest difference %3.0f of 255, pixels over 8: %.2f %%, over 24: %.2f %% | mean on blood %.2f | darkness of all %.4f'%(d.max(),(d>8).mean()*100,(d>24).mean()*100,d[blood].mean(),(255-b).sum()/(255-a).sum()))
