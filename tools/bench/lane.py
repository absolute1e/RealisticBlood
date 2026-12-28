# Looks at the runs that rn.lua leaves on a wall after ten shots at one place, four times as fine as the pixels of the map: lane.py results/rn.txt
# No place belongs to two of them, and between any two there is wall.
import sys,numpy as np
from PIL import Image
N=4; P='../../42/media/textures/RB/RB_%s.png'; T,G=[np.asarray(Image.open(P%n).convert('RGBA'))[...,3] for n in ('trail','run')]; scenes={}
for l in open(sys.argv[1],encoding='utf-8',errors='replace'):
    p=l.split('\t')
    if p[0]=='RUN': scenes.setdefault(p[1],[]).append((p[2],int(float(p[3])),[float(v) for v in p[4:]]))
bad=0; near=99
for n,runs in scenes.items():
    x0=min(r[2][0] for r in runs)//1-12; y0=min(r[2][1] for r in runs)//1-12; X,Y=np.meshgrid(x0+(np.arange(260*N)+.5)/N,y0+(np.arange(420*N)+.5)/N); own=np.zeros(X.shape,int)
    for i,(kind,k,v) in enumerate(runs,1):
        if kind=='trail': x,y,h=v; u,w=X-x,Y-y; on=(u>=0)&(u<11)&(w>=0)&(w<h); a=T[np.clip(w,0,193).astype(int),(k*72+np.clip(u,0,10)).astype(int)]
        else:
            x1,y1,x2,y2,x3,y3=v; u=(X-x1)/(x2-x1); w=(Y-y1-(y2-y1)*u)/(y3-y2); on=(u>=0)&(u<1)&(w>=0)&(w<1); a=G[(np.clip(w,0,.999)*128).astype(int),(k*32+np.clip(u,0,.999)*32).astype(int)]
        a=on&(a>38); bad+=(own[a]>0).any(); own[a]=i
    for row in own:
        q=np.nonzero(row)[0]; c=np.nonzero(row[q][1:]!=row[q][:-1])[0]
        if len(c): near=min(near,((q[c+1]-q[c]-1)/N).min())
bad+=near<1
print('ok   ' if not bad and scenes else 'FAIL ','no two runs lie on each other or touch:',len(scenes),'walls,',sum(map(len,scenes.values())),'runs, least wall between two:',near,'pixels')
