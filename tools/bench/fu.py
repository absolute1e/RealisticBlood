# Pictures of fu.lua. fu.py check: how much blood is seen on each piece of furniture and how much of it hangs over its edge, test N and now; fu.py draw OUT.png
import sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image,ImageDraw,ImageFont
import comp4
RU=dict(table='стол',long='длинный стол',chair='стул',armchair='кресло',couch='диван',drawers='тумба',bed='кровать',counter='столешница, юг',lowtable='низкий стол',counterN='столешница, север',counterE='столешница, восток',counterW='столешница, запад',corner='угол и две стороны',corner2='угловая 2',corner3='угловая 3',corner4='угловая 4',sink='с раковинами',dresser='комод',mirror='комод с зеркалом',dark='комод 2',bedS='кровать, юг')
def one(a):
    t,n=a; pr={}; comp4.version(t); im=comp4.render('shots/fu_%s_%s.txt'%a,size=(330,250),scale=1.7,center=(100.35,99.9) if n not in('long','couch','bed','counter','counterN','sink','corner') else (100.75,99.9),probe=pr); th=pr['thing']; l=pr['laid']>.25; return a,(int((l&th).sum()),int(l.sum()),int((pr['over']>.25).sum())),im
if __name__=='__main__':
    draw=sys.argv[1]=='draw'; names=[n for n in RU if n.startswith('counter') or n in('corner','sink','dresser','bedS')] if draw and len(sys.argv)>3 else list(RU)
    with ProcessPoolExecutor(5) as ex: R=[r for r in ex.map(one,[(t,n) for t in ('P' if draw else 'NP') for n in names])]
    if not draw:
        C={a:c for a,c,_ in R}; bad=0
        for n in RU:
            o,w=C['N',n],C['P',n]; good=o[0]==0 and w[0]>150 and w[2]<=.01*w[1]; bad+=not good; print('ok  ' if good else 'FAIL',n.ljust(9),'blood seen on it: test N',o[0],', now',w[0],'| of it over an edge, on a front or in the air',w[2])
        print('bad',bad)
    else:
        f=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',17); G={a:i for a,_,i in R}; per=3; W,H=330,250; o=Image.new('RGB',(per*(W+6),(len(names)+2)//3*(H+34)),(20,20,20)); d=ImageDraw.Draw(o)
        for i,n in enumerate(names): x,y=i%per*(W+6),i//per*(H+34); d.text((x+8,y+6),RU[n],fill=(255,232,90),font=f); o.paste(G['P',n],(x,y+30))
        o.save(sys.argv[2])
