# Pictures of cv.lua. cv.py check: how much flying blood lies on the picture of each thing, test M and now. cv.py draw OUT.png AGE: behind it in test M, behind it now, in front of it now.
# Needs the sprites in tools/portable/things (Grab.java).
import sys,os
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image,ImageDraw,ImageFont
import comp4
NAMES=['tower','pole','lamp','tree','bush','hedge','mesh','window','door','curtain','table','fridge','car','stairs','faded']
RU=dict(tower='радиовышка',pole='столб',lamp='фонарь',tree='дерево',bush='куст',hedge='живая изгородь',mesh='сетка',window='окно',door='открытая дверь',curtain='штора',table='стол',fridge='холодильник',car='машина (схема)',stairs='лестница',faded='стена, прозрачная у игрока')
AGES=(5,11,20)
def centre(n,s):
    if n=='tower': return (85.0,84.6) if s=='b' else (103.6,103.2)
    if n in('mesh','window','curtain','faded'): return (99.3,98.3) if s=='b' else (99.6,99.0)
    if n=='door': return (98.6,99.2) if s=='b' else (99.4,99.6)
    low=n in('bush','hedge','table','fridge','car','stairs'); return ((99.4,99.4) if low else (98.6,98.6)) if s=='b' else (100.6,100.6)
def one(a):
    tag,n,s,age=a; pr={}; f='shots/cv_%s_%s_%s_%d.txt'%(tag,n,s,age); size=(300,300)
    im=comp4.render(f,size=size,scale=1.0,center=centre(n,s),probe=pr); q=pr['blood']>.25; return a,(int((q&pr['thing']).sum()),int(q.sum())),im
if __name__=='__main__':
    what=sys.argv[1]
    if what=='check':
        jobs=[(t,n,s,a) for t in 'MN' for n in NAMES for s in 'bf' for a in AGES]
        with ProcessPoolExecutor(8) as ex: got={a:c for a,c,_ in ex.map(one,jobs)}
        S=lambda t,n,s,i:sum(got[t,n,s,a][i] for a in AGES); bad=0
        for n in NAMES:
            a,b,c,d=S('M',n,'b',0),S('N',n,'b',0),S('M',n,'f',0),S('N',n,'f',0); own=n in('tree','car','faded'); good=(b==a if own else b<=.12*max(a,1)) and d>=.97*c and S('N',n,'b',1)>0
            bad+=not good; print('ok  ' if good else 'FAIL',n.ljust(8),'behind: blood on it',a,'->',b,'| beside it and in the gaps',S('M',n,'b',1)-a,'->',S('N',n,'b',1)-b,'| in front: on it',c,'->',d)
        print('bad',bad)
    else:
        age=int(sys.argv[2+1]); f=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',15); W=250; H=236; per=5; rows=(len(NAMES)+per-1)//per
        o=Image.new('RGB',(per*(W+6),rows*(3*(H+3)+36)),(20,20,20)); d=ImageDraw.Draw(o); three=(('M','b','за: было, test M'),('N','b','за: стало'),('N','f','перед: стало'))
        with ProcessPoolExecutor(8) as ex: ims={a[:3]:i for a,_,i in ex.map(one,[(t,n,s,age) for n in NAMES for t,s,_ in three])}
        for i,n in enumerate(NAMES):
            x=i%per*(W+6); y=i//per*(3*(H+3)+36); d.text((x+6,y+8),RU[n],fill=(255,232,90),font=f)
            for k,(t,s,w) in enumerate(three): im=ims[t,n,s].crop((25,32,25+W,32+H)); o.paste(im,(x,y+30+k*(H+3))); d.text((x+6,y+33+k*(H+3)),w,fill=(255,255,255),font=f,stroke_width=2,stroke_fill=(0,0,0))
        o.save(sys.argv[2])
