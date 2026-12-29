# Compares the pictures of pm.lua of test M and now (pm.py check), or puts five stages side by side (pm.py draw OUT.png). MODDIR is not needed: the pictures of both are the same files.
import sys,os
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image,ImageDraw,ImageFont
import comp4
def one(a):
    comp4.version(a[0]); return a,comp4.render('shots/pm_%s_%s_%d.txt'%a,size=(330,210),scale=1.7,center=(100.35,100.35))
if __name__=='__main__':
    if sys.argv[1]=='check':
        J=[(t,s,i) for t in 'MP' for s in ('11','12','13','21','22','23','31','32','33') for i in range(1,9)]
        with ProcessPoolExecutor(8) as ex: G=dict(ex.map(one,J))
        bad=0; n=0
        for t,s,i in J:
            if t=='M': n+=1; d=np.abs(np.asarray(G[t,s,i]).astype(int)-np.asarray(G['P',s,i]).astype(int)); bad+=d.max()>0
        print('ok  ' if bad==0 else 'FAIL','puddles as in test M, pixel by pixel: pictures',n,'different',bad)
    else:
        f=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',18); o=Image.new('RGB',(330*2+230,30+5*213),(20,20,20)); d=ImageDraw.Draw(o); d.text((120+110,5),'test M',fill=(255,232,90),font=f); d.text((120+440,5),'новое',fill=(255,232,90),font=f)
        with ProcessPoolExecutor(8) as ex: G=dict(ex.map(one,[(t,'11',i) for t in 'MP' for i in range(1,6)]))
        for i in range(5):
            d.text((8,30+i*213+90),('12 %','30 %','50 %','70 %','92 %')[i]+' роста',fill=(230,230,230),font=f)
            for k,t in enumerate('MP'): o.paste(G[t,'11',i+1],(120+k*335,30+i*213))
        o.crop((0,0,120+670,30+5*213)).save(sys.argv[2])