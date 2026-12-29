# Pictures of rg.lua. rg.py check: blood that is seen on the rug and beside it, test N, now, and on bare boards; rg.py draw OUT.png
import sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image,ImageDraw,ImageFont
import comp4
def one(a):
    t,n=a; comp4.version(t); f='shots/rg_%s_%s.txt'%a; kw=dict(size=(430,300),scale=1.6,center=(100.2,100.0)); im=comp4.render(f,**kw)
    A=[l for l in open(f) if l[0]!='A']; open(f+'.nobody','w').writelines(A); open(f+'.clean','w').writelines(l for l in A if l[0] not in 'XCY'); return a,im,comp4.render(f+'.nobody',**kw),comp4.render(f+'.clean',**kw)
J=[(t,n) for t in 'NP' for n in('rug','bare','mat')]+[('P','before'),('P','loaded')]
if __name__=='__main__':
    with ProcessPoolExecutor(5) as ex: G={a:(i,b,c) for a,i,b,c in ex.map(one,J)}
    if sys.argv[1]=='check':
        red=lambda k:(np.abs(np.asarray(G[k][1]).astype(int)-np.asarray(G[k][2]).astype(int)).sum(-1)>14)
        base=(np.abs(np.asarray(G['P','rug'][2]).astype(int)-np.asarray(G['P','bare'][2]).astype(int)).sum(-1)>30)
        for t in 'NP': m,o=red((t,'rug')),red((t,'bare')); print(t,'blood seen on the rug',int((m&base).sum()),'of',int((o&base).sum()),'on bare boards there | beside it',int((m&~base).sum()),'of',int((o&~base).sum()))
        m,o=red(('P','rug')),red(('P','bare')); n=red(('N','rug')); l=red(('P','loaded')); e=red(('P','before')); good=(n&base).sum()<.05*(o&base).sum() and (m&base).sum()>.6*(o&base).sum() and abs(int((l&base).sum())-int((e&base).sum()))<.1*(e&base).sum()
        print('ok  ' if good else 'FAIL','the bench shows the fault in test N, and now the blood lies on the rug; before saving',int((e&base).sum()),'and after loading',int((l&base).sum()))
    else:
        f=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',17); W,H=430,300; T=[(('N','rug'),'ковёр: было, test N'),(('P','rug'),'ковёр: стало'),(('P','loaded'),'другой выстрел, после загрузки'),(('P','mat'),'коврик у двери')]
        o=Image.new('RGB',(2*(W+6),2*(H+32)),(20,20,20)); d=ImageDraw.Draw(o)
        for i,(k,t) in enumerate(T): x,y=i%2*(W+6),i//2*(H+32); d.text((x+8,y+6),t,fill=(255,232,90),font=f); o.paste(G[k][0],(x,y+30))
        o.save(sys.argv[2])