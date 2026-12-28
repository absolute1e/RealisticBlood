# The picture for the user: a wall from near and from afar, old version left, new right. sj.py old|new OUT [near|far]: renders moments of sq.lua; sj.py join OUT NAME_OLD: one picture.
import sys
from PIL import Image,ImageDraw,ImageFont
v,o=sys.argv[1:3]
VIEWS={'dry1':('outside_200',2.6,(98.9,96.9),(930,600)),'dry2':('outside_600',2.6,(98.9,96.9),(930,600)),'near':('outside_25',3.6,(98.4,96.9),(930,600)),'far':('outside_25',1.05,(100,97),(930,460)),'later':('outside_200',2.2,(99.3,96.9),(930,560))}
if v!='join':
    import comp4
    for n in (sys.argv[3].split(',') if len(sys.argv)>3 else VIEWS): t,k,c,z=VIEWS[n]; comp4.render('shots/sq_%s_%s.txt'%(v,t),size=z,scale=k,center=c,actors=False).save('%s/sj_%s_%s.png'%(o,n,v))
else:
    f=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',20); rows=[('dry1','Стена через 200 секунд после 15 выстрелов, кровь засохла'),('dry2','Она же через 600 секунд')] if len(sys.argv)>4 else [('near','Стена вблизи, 25 секунд после 15 выстрелов (8 из дробовика)'),('far','Та же стена издалека'),('later','Она же через 200 секунд, кровь засохла')]
    r=Image.new('RGB',(1876,sum(VIEWS[n][3][1]+66 for n,_ in rows)),(24,24,26)); q=ImageDraw.Draw(r); y=0
    for n,t in rows:
        q.text((8,y+6),t,font=f,fill=(240,240,240)); q.text((8,y+36),sys.argv[3],font=f,fill=(255,226,80)); q.text((954,y+36),'новое',font=f,fill=(120,230,120))
        for j,w in enumerate(('old','new')): r.paste(Image.open('%s/sj_%s_%s.png'%(o,n,w)),(j*946,y+62))
        y+=VIEWS[n][3][1]+66
    r.save(o+'/wall_old_and_new.png'); print(r.size)
