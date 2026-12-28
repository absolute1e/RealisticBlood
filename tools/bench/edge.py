import sys,numpy as np,comp4
for n in('pool1','pool2'):
    r=[]
    for v in('old','new'):
        a=np.asarray(comp4.render('shots/cmp_%s_%s.txt'%(n,v),size=(460,340),scale=2,center=(100.35,100.6),actors=False).convert('L')).astype(float); g=np.hypot(*np.gradient(a)); r.append(np.sort(g.ravel())[::-1][:2000].mean())
    print(sys.argv[1],n,'sharpness: G %.0f, new %.0f'%tuple(r))
