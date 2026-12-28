# Two versions side by side, from the scenes of cmp.lua. cmp.py old|new OUT_FOLDER draws the scenes of one version (MODDIR: its folder 42), cmp.py join FOLDER OUT.png
import sys,os,comp4
from PIL import Image,ImageDraw,ImageFont
Z=2      # like the game with the camera close
S=(('cloud1','Облако, белая плитка',(99.35,98.55)),('cloud2','Облако, трава',(99.35,98.55)),('cloud3','Облако, доски',(99.35,98.55)),
   ('string1','Нити, пистолет, 0,17 с',(99.45,98.95)),('string2','то же, 0,30 с',(99.45,98.95)),('string3','Нити, дробовик, 0,17 с',(99.45,98.95)),('string4','то же, 0,30 с',(99.45,98.95)),
   ('wall1','Стена, 3 с',(99.5,97.1)),('wall2','Стена, 45 с',(99.5,97.1)),('window1','Стык стены с окном, 3 с',(100.25,96.85)),('window2','то же, 45 с',(100.25,96.85)),
   ('pool1','Лужа, размер 2, плитка',(100.35,100.6)),('pool2','Лужа, размер 2, бетон',(100.35,100.6)))
W,H=230,170
if sys.argv[1]!='join':
    for n,_,c in S: comp4.render('shots/cmp_%s_%s.txt'%(n,sys.argv[1]),size=(W*Z,H*Z),scale=Z,center=c,actors=False).save('%s/cmp_%s_%s.png'%(sys.argv[2],n,sys.argv[1]))
else:
    f=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',20); w,h=W*Z,H*Z; g=8; cols=2; rows=(len(S)+cols-1)//cols
    r=Image.new('RGB',(cols*(2*w+g+24),rows*(h+34)+36),(24,24,26)); d=ImageDraw.Draw(r)
    for i in range(cols):
        x=i*(2*w+g+24); d.text((x+w//2-40,8),'test G',font=f,fill=(255,226,80)); d.text((x+w+g+w//2-40,8),'новое',font=f,fill=(120,230,120))
    for i,(n,t,_) in enumerate(S):
        x,y=(i%cols)*(2*w+g+24),36+(i//cols)*(h+34); d.text((x+6,y+4),t,font=f,fill=(235,235,235))
        for j,v in enumerate(('old','new')): r.paste(Image.open('%s/cmp_%s_%s.png'%(sys.argv[2],n,v)),(x+j*(w+g),y+30))
    r.save(sys.argv[3]); print(r.size)
