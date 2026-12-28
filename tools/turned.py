# Draws the marks of the floor as they look on the map: turned, in the perspective of the game, at its scale (a tile is 128 x 64).
# The game can keep such pictures in its own picture of the floor, but it cannot turn them. Reads the sheets of the mod.
# Usage: turned.py FOLDER_WITH_SHEETS OUT_FOLDER LUA_FILE
import numpy as np, sys, os, math
from PIL import Image
SRC,OUT,LUA=sys.argv[1:4]
# kind: sheet, cell size, cells in a row, shapes, frames (their cells), sizes (half length, half width in tiles), directions
FR=[0,3,6,9,12,15]
def marks(name,cw,ch,row,shapes,sizes,dirs,count=8): return dict(sheet=name,cw=cw,ch=ch,row=row,shapes=shapes,cells=[lambda s,f=f:f*count+s for f in FR],sizes=sizes,dirs=dirs)
KINDS={
 'burst':marks('burst',192,96,10,range(8),[(.68,.33)],12), 'spray':marks('spray',192,96,10,range(8),[(.78,.38)],12),
 'speck':marks('speck',128,128,8,range(8),[(.31,.21)],8), 'splash':marks('wall',128,128,8,range(8),[(.31,.26)],4),
 'drop':marks('spot',64,64,16,range(0,8),[(.10,.09),(.15,.135)],4,16), 'streak':marks('spot',64,64,16,range(8,16),[(.15,.10),(.215,.14)],12,16),
 'seam':marks('spot',64,64,16,range(8,12),[(.135,.045)],4,16), 'flesh':dict(sheet='flesh',cw=32,ch=32,row=4,shapes=range(3),cells=[lambda s:s]*2,sizes=[(.1,.09)],dirs=1),
}
W2,H2=.58,.3635
for look,n,sheets in(('pool',12,4),('rag',9,3),('soft',7,3)):
    KINDS[look]=dict(sheet=None,cw=128,ch=80,row=8,shapes=range(n),cells=[lambda s,f=f:(s%3)*30+f for f in(14,17,20,23,26,28,29)],sizes=[(W2*.72,H2*.72),(W2*.95,H2*.95)],dirs=8,look=look)
cache={}
def cell(k,s,c):
    n=KINDS[k]['sheet'] or '%s_%d'%(KINDS[k]['look'],s//3)
    if n not in cache:
        im=np.asarray(Image.open(os.path.join(SRC,'RB_%s.png'%n)).convert('RGBA')).astype(np.float32); cache[n]=im
    d=KINDS[k]; x,y=(c%d['row'])*d['cw'],(c//d['row'])*d['ch']; return cache[n][y:y+d['ch'],x:x+d['cw']]
SS=3
def turn(img,al,ac,ang):
    # corners of the mark on the screen
    dx,dy=math.cos(ang),math.sin(ang); pts=[]
    for u,v in((-1,-1),(1,-1),(1,1),(-1,1)):
        wx=dx*al*u-dy*ac*v; wy=dy*al*u+dx*ac*v; pts.append(((wx-wy)*64,(wx+wy)*32))
    x0=math.floor(min(p[0] for p in pts))-1; x1=math.ceil(max(p[0] for p in pts))+1; y0=math.floor(min(p[1] for p in pts))-1; y1=math.ceil(max(p[1] for p in pts))+1
    gy,gx=np.mgrid[0:(y1-y0)*SS,0:(x1-x0)*SS]; sx=(gx+.5)/SS+x0; sy=(gy+.5)/SS+y0
    a=sx/64; b=sy/32; wx=(a+b)/2; wy=(b-a)/2; u=(wx*dx+wy*dy)/al; v=(-wx*dy+wy*dx)/ac
    h,w=img.shape[:2]; px=(u+1)/2*w-.5; py=(v+1)/2*h-.5
    ok=(u>-1)&(u<1)&(v>-1)&(v<1); ix=np.clip(np.floor(px).astype(int),0,w-2); iy=np.clip(np.floor(py).astype(int),0,h-2)
    fx=np.clip(px-ix,0,1)[...,None]; fy=np.clip(py-iy,0,1)[...,None]
    pre=img.copy(); pre[...,:3]*=pre[...,3:]/255
    s=(pre[iy,ix]*(1-fx)+pre[iy,ix+1]*fx)*(1-fy)+(pre[iy+1,ix]*(1-fx)+pre[iy+1,ix+1]*fx)*fy; s*=ok[...,None]
    H,W=(y1-y0),(x1-x0); s=s.reshape(H,SS,W,SS,4).mean((1,3)); al_=s[...,3:]; rgb=np.where(al_>1,s[...,:3]*255/np.maximum(al_,1),0); return np.dstack([rgb,al_]),x0,y0
items=[]
for k,d in KINDS.items():
    for si,(al,ac) in enumerate(d['sizes']):
        for s in d['shapes']:
            for a in range(d['dirs']):
                ang=a*2*math.pi/d['dirs']; fr=[turn(cell(k,s,c(s)),al,ac,ang) for c in d['cells']]
                # cut the empty border, the same for all frames
                m=np.max([f[0][...,3] for f in fr],0)>2; ys=np.where(m.any(1))[0]; xs=np.where(m.any(0))[0]
                if not len(ys): ys=xs=np.array([0,1])
                y0,y1,x0,x1=ys[0],ys[-1]+1,xs[0],xs[-1]+1
                items.append((k,si,s-d['shapes'][0],a,[f[0][y0:y1,x0:x1] for f in fr],int(fr[0][1]+x0),int(fr[0][2]+y0)))
SZ=2048; sheets=[]; order=sorted(range(len(items)),key=lambda i:-items[i][4][0].shape[0]); cur=None; place={}
for i in order:
    fr=items[i][4]; h,w=fr[0].shape[:2]; tw=(w+1)*len(fr)
    if cur is None or cur['x']+tw>SZ:
        if cur is not None: cur['y']+=cur['h']+1; cur['x']=0; cur['h']=h
        if cur is None or cur['y']+h>SZ: cur=dict(img=np.zeros((SZ,SZ,4),np.uint8),x=0,y=0,h=h); sheets.append(cur)
    for j,f in enumerate(fr): cur['img'][cur['y']:cur['y']+h,cur['x']+j*(w+1):cur['x']+j*(w+1)+w]=np.round(f)
    place[i]=(len(sheets)-1,cur['x'],cur['y'],w,h); cur['x']+=tw; cur['h']=max(cur['h'],h)
os.makedirs(OUT,exist_ok=True)
for n,s in enumerate(sheets):
    img=s['img']; a=img[...,3].astype(float); l=img[...,0].astype(float)
    if n<99:
        # keep the grey where the picture is clear, or filtering would darken the edges; fewer values pack better
        m=a>2
        for _ in range(2):
            q=np.zeros_like(l); c=np.zeros_like(l)
            for dy,dx in((0,1),(0,-1),(1,0),(-1,0)): mm=np.roll(m,(dy,dx),(0,1)); q+=np.roll(l,(dy,dx),(0,1))*mm; c+=mm
            f=(~m)&(c>0); l[f]=q[f]/c[f]; m|=f
        grey=np.round(np.where(m,l,178)/8)*8; out=np.dstack([np.clip(grey,0,255)]*3+[np.round(a/5)*5]).astype(np.uint8)
    p=os.path.join(OUT,'RB_floor_%d.png'%n); Image.fromarray(out).save(p,optimize=True); print(p,os.path.getsize(p)//1024,'KB')
lines=['-- Made by tools/turned.py: where each turned picture is. Sheet, x, y, width, height of its first frame (the others stand to the','-- right of it, one pixel apart), and its place from the middle of the mark in pixels.','require "RealisticBlood/RB_Core"','','RealisticBlood.TURNED = {']
for k,d in KINDS.items():
    lines.append('    %s = { shapes = %d, dirs = %d, frames = %d, sizes = { %s }, at = {'%(k,len(list(d['shapes'])),d['dirs'],len(d['cells']),', '.join('{ %.4f, %.4f }'%s for s in d['sizes'])))
    row=[]
    for i,it in enumerate(items):
        if it[0]==k: row.append('%d,%d,%d,%d,%d,%d,%d'%(place[i]+(it[5],it[6])))
    for i in range(0,len(row),6): lines.append('        '+', '.join(row[i:i+6])+',')
    lines.append('    } },')
lines.append('}'); lines.append('RealisticBlood.TURNED_SHEETS = %d'%len(sheets)); open(LUA,'w').write('\n'.join(lines)+'\n')
print(len(items),'pictures',len(sheets),'sheets')
