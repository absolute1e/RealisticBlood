# Pictures of bp.lua, one version at a time: MODDIR=the folder 42 of that version, bp.py K|L OUT.png near|far ; then: bp.py join LEFT.png RIGHT.png OUT.png "left" "right"
import sys
from PIL import Image,ImageDraw,ImageFont
def font(n):
    try: return ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',n)
    except OSError: return ImageFont.load_default()
if sys.argv[1]=='join':
    a,b=Image.open(sys.argv[2]),Image.open(sys.argv[3]); o=Image.new('RGB',(a.width+b.width+16,a.height+44),(20,20,20)); d=ImageDraw.Draw(o)
    o.paste(a,(0,44)); o.paste(b,(a.width+16,44)); d.text((12,8),sys.argv[5],fill=(255,232,90),font=font(24)); d.text((a.width+28,8),sys.argv[6],fill=(255,232,90),font=font(24)); o.save(sys.argv[4]); sys.exit()
import comp4
tag,out,what=sys.argv[1:4]
if what=='near':
    W,H=300,215; o=Image.new('RGB',(W*3+8,(H+4)*4),(20,20,20)); d=ImageDraw.Draw(o); names=('1-й удар','2-й удар','3-й удар','последний, в голову')
    for k in range(12):
        im=comp4.render('shots/bp_%s_%d.txt'%(tag,k),size=(W,H),scale=1.45 if k<9 else 1.2,center=(99.75,100.25)); x,y=k%3*(W+4),k//3*(H+4); o.paste(im,(x,y)); d.text((x+7,y+5),names[k//3],fill=(255,255,255),font=font(14),stroke_width=2,stroke_fill=(0,0,0))
    o.save(out)
else: comp4.render('shots/bp_%s_far.txt'%tag,size=(908,520),scale=1.0,center=(100.4,100.3)).save(out)
