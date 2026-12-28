import sys,comp4
from PIL import Image,ImageDraw
W,H=230,200; r=Image.new('RGB',(W*8,H*3)); T=(3,6,10,14,18,22,27,33)
for j,w in enumerate(('bat','pistol','shotgun')):
    for k in range(8):
        im=comp4.render('shots/fl_%s_%d.txt'%(w,k+1),size=(W,H),scale=1.5,center=(99.55,99.05),actors=False); ImageDraw.Draw(im).text((4,4),'%s %.2f s'%(w,T[k]/60),fill=(255,255,255)); r.paste(im,(W*k,H*j))
r.save(sys.argv[1])
