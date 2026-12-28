# sr.py old|new OUT: renders what sr.lua and cw.lua left (MODDIR: folder 42 of that version). sr.py join OUT: compares the short runs pixel by pixel and makes one picture.
import sys,numpy as np,comp4
from PIL import Image,ImageDraw,ImageFont
v,o=sys.argv[1:3]
if v!='join':
    comp4.render('shots/sr_%s.txt'%v,size=(420,360),scale=1,center=(100,96.6),actors=False).save('%s/sr1_%s.png'%(o,v))
    comp4.render('shots/sr_%s.txt'%v,size=(930,420),scale=3,center=(98.6,96.1),actors=False).save('%s/sr3_%s.png'%(o,v))
    comp4.render('shots/ten_%s.txt'%v,size=(930,600),scale=4,center=(99.6,97.1),actors=False).save('%s/ten_%s.png'%(o,v))
    comp4.render('shots/cw_%s.txt'%v,size=(930,560),scale=1.7,center=(98.6,96.3),actors=False).save('%s/cw_wall_%s.png'%(o,v))
    comp4.render('shots/cw_%s.txt'%v,size=(930,600),scale=4,center=(98.4,96.9),actors=False).save('%s/near_%s.png'%(o,v))
else:
    a,b=[np.asarray(Image.open('%s/sr1_%s.png'%(o,n))).astype(float) for n in ('old','new')]; d=np.abs(a-b).mean(2); bg=np.median(a.reshape(-1,3),0); on=(np.abs(a-b)>0).any(2)
    ink=[np.clip((x.max()-x.mean(2))/x.max(),0,1) for x in (a,b)]
    m=(np.abs(a-a[0,0]).sum(2)>0); print('pixels that differ by more than 16 of 255:',int((d>16).sum()),'| largest %.0f'%d.max(),'| blood in all: test G %.1f, new %.1f'%tuple(x.sum() for x in ink))
    f=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',20); rows=[('sr3','Одни и те же короткие струйки, увеличено в 3 раза',420),('cw_wall','Стена: четыре выстрела из дробовика, 45 секунд спустя',560),('near','То же вблизи',600),('ten','10 выстрелов из дробовика в одно место, 45 секунд спустя, вблизи',600)]
    r=Image.new('RGB',(1876,sum(h+66 for _,_,h in rows)),(24,24,26)); q=ImageDraw.Draw(r); y=0
    for n,t,h in rows:
        q.text((8,y+6),t,font=f,fill=(240,240,240)); q.text((8,y+36),'настоящий test G (коммит 6ca75c0)',font=f,fill=(255,226,80)); q.text((954,y+36),'новое',font=f,fill=(120,230,120))
        for j,v in enumerate(('old','new')): r.paste(Image.open('%s/%s_%s.png'%(o,n,v)),(j*946,y+62))
        y+=h+66
    r.save(o+'/runs_G_and_new.png'); print(r.size)
