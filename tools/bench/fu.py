# Pictures of fu.lua. fu.py check: how much blood is seen on each piece of furniture and how much of it hangs over its edge, test N and now; fu.py draw OUT.png
import sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image,ImageDraw,ImageFont
import comp4
RU=dict(table='стол',long='длинный стол',chair='стул',armchair='кресло',couch='диван',drawers='тумба',bed='кровать',counter='столешница',lowtable='низкий стол')
def one(a):
    t,n=a; pr={}; comp4.version(t); im=comp4.render('shots/fu_%s_%s.txt'%a,size=(330,250),scale=1.7,center=(100.35,99.9) if n not in('long','couch','bed','counter') else (100.75,99.9),probe=pr); th=pr['thing']; l=pr['laid']>.25; return a,(int((l&th).sum()),int(l.sum())),im
if __name__=='__main__':
    with ProcessPoolExecutor(5) as ex: R=[r for r in ex.map(one,[(t,n) for t in 'NP' for n in RU])]
    if sys.argv[1]=='check':
        C={a:c for a,c,_ in R}; bad=0
        for n in RU:
            o,w=C['N',n],C['P',n]; good=o[0]==0 and w[0]>250 and w[1]-w[0]<=.12*w[1]; bad+=not good; print('ok  ' if good else 'FAIL',n.ljust(9),'blood seen on it: test N',o[0],', now',w[0],'| of it on its shadow or the floor beside',w[1]-w[0])
        print('bad',bad)
    else:
        f=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',17); G={a:i for a,_,i in R}; per=3; W,H=330,250; o=Image.new('RGB',(per*(W+6),3*(H+34)),(20,20,20)); d=ImageDraw.Draw(o)
        for i,n in enumerate(RU): x,y=i%per*(W+6),i//per*(H+34); d.text((x+8,y+6),RU[n],fill=(255,232,90),font=f); o.paste(G['P',n],(x,y+30))
        o.save(sys.argv[2])