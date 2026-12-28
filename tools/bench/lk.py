# Thickness and darkness of short and long runs that lk.lua put side by side.
import numpy as np,comp4
im=np.asarray(comp4.render('shots/lk.txt',size=(1300,900),scale=4,center=(99.75,97.5),actors=False)).astype(float); cx=(99.75-97.5)*64
W=np.array((197,191,173.)); print('shape: short thickness, darkness | long')
S=[]
for k in range(16):
    x=97.5+k*.3; X=((x-98.02)*64-cx)*4+650; top=((x+98.02)*32-.8*192-(99.75+97.5)*32)*4+450; r=[]
    for a in (.1,):
        part=im[max(0,int(top+40)):int(top+290),int(X-12):int(X+13)]; part=part[(part.shape[0]//8):]; bg=np.median(part.reshape(-1,3),0); d=np.clip((bg-part).sum(2)/bg.sum(),0,1); on=d>.3; r=[on.sum(1).mean()/4,d[on].mean() if on.any() else 0]
    S.append(r)
S=np.array(S);
for k in range(8): print(k,'%.2f px %.2f | %.2f px %.2f'%(*S[2*k],*S[2*k+1]))
print('mean: short %.2f px %.3f | long %.2f px %.3f'%(*S[::2].mean(0),*S[1::2].mean(0)))
