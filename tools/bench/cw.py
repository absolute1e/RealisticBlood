# Clouds of test G and of the present version on four floors, and a wall with runs. The clouds are those of cl.lua; of ten shots the one is shown that is nearest to the mean
# in size and density. cw.py cloud VERSION OUT_FOLDER (MODDIR: its folder 42), cw.py wall old|new OUT_FOLDER, cw.py join FOLDER OUT.png
import sys,numpy as np,comp4
from PIL import Image,ImageDraw,ImageFont
LUM=np.array([.299,.587,.114]); M=(('Grass','трава'),('Wood','доски'),('Ceramic','белая плитка'),('Concrete','бетон'))
comp4.COL.update(Wood=(198,152,82),Ceramic=(226,226,220))
if sys.argv[1]=='cloud':
    V=sys.argv[2]; base=np.array([.42,.05,.048])*255@LUM
    for m,_ in M:
        kw=dict(size=(230,190),scale=1,center=(99.6,98.75),actors=False); d=[]; ims=[]
        for s in range(1,11):
            f='shots/cl_%s_%s_%d_3.txt'%(V,m,s); L=open(f).read().split('\n'); n='shots/cw_tmp_%s.txt'%V; ims.append(f)
            if s==1: open(n,'w').write('\n'.join(l for l in L if l[:1] in('F','G','O'))); b=np.asarray(comp4.render(n,**kw)).astype(float)
            open(n,'w').write('\n'.join(l for l in L if l[:1] in('F','G','O') or l.startswith('Y') and 'RB_mist' in l)); a=np.asarray(comp4.render(n,**kw)).astype(float)
            q=np.clip((b-a)@LUM/np.maximum(b@LUM-base,8),0,1); on=q>.1; d.append((q[q>=np.percentile(q[on],75)].mean(),on.sum()))
        d=np.array(d); i=np.abs(d/d.mean(0)-1).sum(1).argmin(); L=open(ims[i]).read().split('\n'); open(n,'w').write('\n'.join(l for l in L if l[:1] in('F','G','O') or l.startswith('Y') and 'RB_mist' in l))
        comp4.render(n,size=(460,380),scale=2,center=(99.6,98.75),actors=False).save('%s/cw_%s_%s.png'%(sys.argv[3],m,V)); open('%s/cw_%s_%s.txt'%(sys.argv[3],m,V),'w').write('%.0f %.0f'%(d.mean(0)[0]*100,d.mean(0)[1]))
elif sys.argv[1]=='wall': comp4.render('shots/cw_%s.txt'%sys.argv[2],size=(930,560),scale=1.7,center=(98.6,96.3),actors=False).save('%s/cw_wall_%s.png'%(sys.argv[3],sys.argv[2]))
else:
    F=sys.argv[2]; f=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',20); r=Image.new('RGB',(1884,2*450+640),(24,24,26)); d=ImageDraw.Draw(r)
    for i,(m,t) in enumerate(M):
        x,y=(i%2)*950,(i//2)*450
        for j,(v,n) in enumerate((('G','test G'),('new','новое'))):
            a,b=open('%s/cw_%s_%s.txt'%(F,m,v)).read().split(); r.paste(Image.open('%s/cw_%s_%s.png'%(F,m,v)),(x+j*468,y+62)); d.text((x+j*468+8,y+34),'%s: плотность %s %%, размер %s'%(n,a,b),font=f,fill=(255,226,80) if j==0 else (120,230,120))
        d.text((x+8,y+6),'Облако, %s'%t,font=f,fill=(240,240,240))
    d.text((8,906),'Стена, четыре выстрела из дробовика, 45 секунд спустя: слева test G, справа новое',font=f,fill=(240,240,240))
    for j,v in enumerate(('old','new')): r.paste(Image.open('%s/cw_wall_%s.png'%(F,v)),(j*946,940))
    r.save(sys.argv[3]); print(r.size)
