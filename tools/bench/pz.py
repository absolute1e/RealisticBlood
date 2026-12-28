# The puddles of pz.lua while the mod draws them (left) and as a part of the floor (right). pz.py OUT.png
import sys,numpy as np,comp4
from PIL import Image
r=Image.new('RGB',(300*6,220*2)); bad=0
for n in range(1,7):
    im=[comp4.render('shots/pz_%d_%s.txt'%(n,w),size=(300,220),scale=.9,center=(100.3,100.4),actors=False) for w in('live','floor')]
    a,b=(np.asarray(i).astype(float) for i in im); d=np.abs(a-b).max(-1); g=np.median(b.reshape(-1,3),0); blood=(np.abs(a-g).sum(-1)>60)|(np.abs(b-g).sum(-1)>60)
    q=d[blood]; print('puddle %d: pixels %5d, mean difference %.1f of 255, more than 60: %.1f%%'%(n,blood.sum(),q.mean(),(q>60).mean()*100)); bad+=q.mean()>16
    for j in(0,1): r.paste(im[j],(300*(n-1),220*j))
r.save(sys.argv[1]); print('ok   live and floor look the same' if not bad else 'FAIL live and floor differ')
