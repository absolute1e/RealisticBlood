# The picture of pw.lua: a row for each wound, 5, 20, 60 and 150 seconds after the puddle began. pw.py OUT.png
import sys
from concurrent.futures import ProcessPoolExecutor
from PIL import Image,ImageDraw,ImageFont
import comp4
RU=dict(blastnear='взрыв рядом',blastfar='взрыв дальше',neck='разрез шеи',shotgun='дробовик',rifle='винтовка',axe='топор, мачете, катана',pistol='пистолет',knife='нож, копьё, вилы',skull='бита, череп разбит',stomp='топот',car='машина',fall='падение')
T=(5,20,60,150); W,H=230,150
def one(a): return a,comp4.render('shots/pw_%s_%d.txt'%a,size=(W,H),scale=1.75,center=(100.0,100.75))
if __name__=='__main__':
    times=dict(l.split() for l in open('shots/pw_times.txt') if l.strip()); f=lambda n:ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',n); names=list(RU); half=(len(names)+1)//2; side=150; col=side+4*(W+3)+16
    o=Image.new('RGB',(2*col,34+half*(H+3)),(20,20,20)); d=ImageDraw.Draw(o)
    with ProcessPoolExecutor(8) as ex: got=dict(ex.map(one,[(n,t) for n in names for t in T]))
    for i,n in enumerate(names):
        x0=i//half*col; y=34+i%half*(H+3); w=RU[n].split(', '); lines=[w[0]+(',' if len(w)>1 else '')]+([', '.join(w[1:])] if len(w)>1 else [])
        for k,l in enumerate(lines): d.text((x0+8,y+44+k*20),l,fill=(255,232,90),font=f(15))
        d.text((x0+8,y+46+len(lines)*20),'вся за %s с'%times[n],fill=(210,210,210),font=f(14))
        for k,t in enumerate(T):
            if i%half==0: d.text((x0+side+k*(W+3)+80,8),'%d с'%t,fill=(255,255,255),font=f(17))
            o.paste(got[n,t],(x0+side+k*(W+3),y))
    o.save(sys.argv[1])