# Pictures of bp.lua, one version at a time: MODDIR=the folder 42 of that version, bp.py K|L|M OUT.png near|far ; then: bp.py join OUT.png PICTURE title PICTURE title ...
# The arrow is the way of the blow.
import sys,math
from PIL import Image,ImageDraw,ImageFont
def font(n):
    try: return ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',n)
    except OSError: return ImageFont.load_default()
if sys.argv[1]=='join':
    a=sys.argv[3:]; ims=[Image.open(p) for p in a[::2]]; o=Image.new('RGB',(sum(i.width for i in ims)+14*(len(ims)-1),ims[0].height+44),(20,20,20)); d=ImageDraw.Draw(o); x=0
    for im,t in zip(ims,a[1::2]): o.paste(im,(x,44)); d.text((x+10,8),t,fill=(255,232,90),font=font(24)); x+=im.width+14
    o.save(sys.argv[2]); sys.exit()
import comp4
tag,out,what=sys.argv[1:4]
def arrow(d,x,y,dx,dy,long,w=3):
    sx,sy=(dx-dy)*64,(dx+dy)*32; n=math.hypot(sx,sy); sx,sy=sx/n,sy/n; ex,ey=x+sx*long,y+sy*long
    for c,q in (((0,0,0),w+3),((255,226,60),w)):
        d.line([(x,y),(ex-sx*6,ey-sy*6)],fill=c,width=q); r=9+(q-w)*.7; d.polygon([(ex+sx*(q-w)*.6,ey+sy*(q-w)*.6)]+[(ex-sx*r*1.3+s*sy*r*.7,ey-sy*r*1.3-s*sx*r*.7) for s in(1,-1)],fill=c)
if what=='near':
    W,H=262,200; o=Image.new('RGB',(W*3+6,(H+3)*4),(20,20,20)); d=ImageDraw.Draw(o); names=('1-й удар','2-й удар','3-й удар','последний, в голову')
    for k in range(12):
        im=comp4.render('shots/bp_%s_%d.txt'%(tag,k),size=(W,H),scale=1.4 if k<9 else 1.1,center=(99.8,100.2)); arrow(ImageDraw.Draw(im),W-16,H-16,-1.1,-.4,48)
        x,y=k%3*(W+3),k//3*(H+3); o.paste(im,(x,y)); d.text((x+6,y+4),names[k//3],fill=(255,255,255),font=font(14),stroke_width=2,stroke_fill=(0,0,0))
    o.save(out)
else:
    W,H=792,470; c=(100.4,100.3); im=comp4.render('shots/bp_%s_far.txt'%tag,size=(W,H),scale=.95,center=c); d=ImageDraw.Draw(im)
    for k in range(3):
        x,y=97.5+k*3.1+1.35,99+k%2*2.6+(k-1)*.75; arrow(d,((x-y)-(c[0]-c[1]))*64*.95+W/2,((x+y)-(c[0]+c[1]))*32*.95+H/2-30,-1.1,-(k-1)*.6,38)
    im.save(out)