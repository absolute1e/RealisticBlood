# Looks at the runs that rn.lua leaves on a wall after ten shots at one place, four times as fine as the pixels of the map: lane.py results/rn.txt
# No place belongs to two of them, and between any two there is wall.
import sys,numpy as np
from PIL import Image
N=4; P='../../42/media/textures/RB/RB_%s.png'; G=np.asarray(Image.open(P%'run').convert('RGBA'))[...,3]; scenes={}
for l in open(sys.argv[1],encoding='utf-8',errors='replace'):
    p=l.split('\t')
    if p[0]!='RUN': continue
    v=[float(q) for q in p[4:]]; run=scenes.setdefault(p[1],{}).setdefault(p[2]+p[3]+(p[12] if len(v)>6 else p[4]),[]); run.append((int(float(p[3])),v if len(v)>6 else v+[0,1]))     # a long one has several pieces
bad=0; near=99
for n,runs in scenes.items():
    runs=list(runs.values()); x0=min(v[0] for r in runs for _,v in r)//1-12; y0=min(v[1] for r in runs for _,v in r)//1-12; X,Y=np.meshgrid(x0+(np.arange(260*N)+.5)/N,y0+(np.arange(420*N)+.5)/N); own=np.zeros(X.shape,int)
    for i,r in enumerate(runs,1):
        a=np.zeros(X.shape,bool)
        for k,v in r:
            x1,y1,x2,y2,x3,y3,v1,v2=v[:8]; u=(X-x1)/(x2-x1); w=(Y-y1-(y2-y1)*u)/(y3-y2); on=(u>=0)&(u<1)&(w>=0)&(w<1); w=v1+(v2-v1)*np.clip(w,0,1)
            a|=on&(G[np.clip(w*128,0,127).astype(int),(k*32+np.clip(u,0,.999)*32).astype(int)]>38)
        bad+=(own[a]>0).any(); own[a]=i
    for row in own:
        q=np.nonzero(row)[0]; c=np.nonzero(row[q][1:]!=row[q][:-1])[0]
        if len(c): near=min(near,((q[c+1]-q[c]-1)/N).min())
bad+=near<1
print('ok   ' if not bad and scenes else 'FAIL ','no two runs lie on each other or touch:',len(scenes),'walls,',sum(map(len,scenes.values())),'runs, least wall between two:',near,'pixels')
