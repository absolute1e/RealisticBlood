# Draws the marks of the floor as they look on the map: turned, in the perspective of the game, at its scale (a tile is 128 x 64).
# The game can keep such pictures in its own picture of the floor, but it cannot turn them. Reads the sheets of the mod.
# The pictures are in colour: where the game draws the floor it replaces the colour a picture is drawn with by the light of the tile
# (FloorShaper, Color.blendBGR), so the red has to be in the picture itself. The colours are written into the Lua file too, and blood that is
# still drawn the usual way takes them from there: both always look the same.
# Usage: turned.py FOLDER_WITH_SHEETS OUT_FOLDER LUA_FILE
import numpy as np, sys, os, math
from concurrent.futures import ProcessPoolExecutor
from PIL import Image
SRC,OUT,LUA=sys.argv[1:4]
# kind: sheet, cell size, cells in a row, shapes, frames (their cells), sizes (half length, half width in tiles), directions
# two grounds: "hard" for boards, tiles, concrete, "soft" for grass, earth, sand, carpet
COLOURS={
 'hard':dict(wet=(.37,.016,.016),dry=(.19,.075,.052),drysmall=(.24,.09,.062)),
 'soft':dict(wet=(.27,.017,.014),dry=(.145,.06,.041),drysmall=(.145,.06,.041)),
 'all':dict(shine=(.62,.42,.42),meat=(.5,.1,.09),meatdry=(.28,.1,.07)),
}
# frames: wet after 0, 3, 6, 9, 12 of 15 steps, then what is dry: one picture, or for marks that vanish the same five steps again
def marks(name,cw,ch,row,shapes,sizes,dirs,count=8,small=False):
    fr=[(f,'wet') for f in(0,3,6,9,12)]+([(f,'drysmall') for f in(0,3,6,9,12)] if small else [(15,'dry')])
    return dict(sheet=name,cw=cw,ch=ch,row=row,shapes=shapes,cells=[lambda s,f=f:f*count+s for f,_ in fr],cols=[c for _,c in fr],sizes=sizes,dirs=dirs,grounds=('hard','soft'))
KINDS={
 'burst':marks('burst',192,96,10,range(12),[(.68,.33)],12,12), 'spray':marks('spray',192,96,10,range(12),[(.78,.38)],12,12),
 'speck':marks('speck',128,128,16,range(12),[(.31,.21)],8,12,True), 'splash':marks('wall',128,128,16,range(12),[(.31,.26)],4,12),
 'drop':marks('spot',64,64,16,[*range(0,8),*range(16,20)],[(.10,.09),(.15,.135)],4,24,True), 'streak':marks('spot',64,64,16,[*range(8,16),*range(20,24)],[(.15,.10),(.215,.14)],12,24,True),
 'seam':marks('spot',64,64,16,range(8,12),[(.135,.045)],4,24), 'flesh':dict(sheet='flesh',cw=32,ch=32,row=4,shapes=range(3),cells=[lambda s:s]*2,cols=['meat','meatdry'],sizes=[(.1,.09)],dirs=1,grounds=('all',)),
 # blunt weapons only (RB_dab): round and oval drops, with a tail, dust, blots
 'dot':marks('dab',64,64,32,range(0,12),[(.04,.04),(.066,.066)],4,40,True), 'tear':marks('dab',64,64,32,range(12,24),[(.085,.085),(.13,.13)],12,40,True),
 'dust':marks('dab',64,64,32,range(24,32),[(.14,.14),(.21,.21)],4,40,True), 'blot':marks('dab',64,64,32,range(32,40),[(.15,.15),(.205,.205)],4,40,True),
 # the drops with a tail of 'streak' once more, for blunt weapons: three lengths and twice as many directions
 'line':marks('spot',64,64,16,[*range(8,16),*range(20,24)],[(.14,.08),(.20,.115),(.275,.13)],24,24,True),
}
W2,H2=.58,.3635
for look,n,sheets in(('pool',12,4),('rag',9,3),('soft',9,3)):
    KINDS[look]=dict(sheet=None,cw=128,ch=80,row=8,shapes=range(n),cells=[lambda s,f=f:(s%3)*30+f for f in(14,17,20,23,26,28,29)],cols=['wet']*5+['dry','shine'],sizes=[(W2*.72,H2*.72),(W2*.95,H2*.95)],dirs=8,look=look,grounds=(('hard',) if look=='pool' else ('soft',)))
    # puddles on their way: they grow through these outlines (Floor.grow), and one whose body was taken away keeps the one it had then, fresh and dry (RB_Pools: CUTS)
    for f in(2,4,6,8,10,12): KINDS['%s_%d'%(look,f)]=dict(KINDS[look],cells=[lambda s,f=f:(s%3)*30+f]*2,cols=['wet','dry'])
cache={}
def cell(k,s,c):
    n=KINDS[k]['sheet'] or '%s_%d'%(KINDS[k]['look'],s//3)
    if n not in cache:
        im=np.asarray(Image.open(os.path.join(SRC,'RB_%s.png'%n)).convert('RGBA')).astype(np.float32); cache[n]=im
    d=KINDS[k]; x,y=(c%d['row'])*d['cw'],(c//d['row'])*d['ch']; return cache[n][y:y+d['ch'],x:x+d['cw']]
SS=3
def turn(img,al,ac,ang,Z=1,SS=SS,box=None):
    # Z: how many times as large. box: its borders before that
    # corners of the mark on the screen
    dx,dy=math.cos(ang),math.sin(ang); pts=[]
    for u,v in((-1,-1),(1,-1),(1,1),(-1,1)):
        wx=dx*al*u-dy*ac*v; wy=dy*al*u+dx*ac*v; pts.append(((wx-wy)*64,(wx+wy)*32))
    x0=math.floor(min(p[0] for p in pts))-1; x1=math.ceil(max(p[0] for p in pts))+1; y0=math.floor(min(p[1] for p in pts))-1; y1=math.ceil(max(p[1] for p in pts))+1
    if box: x0,y0,x1,y1=box
    gy,gx=np.mgrid[0:(y1-y0)*SS*Z,0:(x1-x0)*SS*Z]; sx=(gx+.5)/SS/Z+x0; sy=(gy+.5)/SS/Z+y0
    a=sx/64; b=sy/32; wx=(a+b)/2; wy=(b-a)/2; u=(wx*dx+wy*dy)/al; v=(-wx*dy+wy*dx)/ac
    h,w=img.shape[:2]; px=(u+1)/2*w-.5; py=(v+1)/2*h-.5
    ok=(u>-1)&(u<1)&(v>-1)&(v<1); ix=np.clip(np.floor(px).astype(int),0,w-2); iy=np.clip(np.floor(py).astype(int),0,h-2)
    fx=np.clip(px-ix,0,1)[...,None]; fy=np.clip(py-iy,0,1)[...,None]
    pre=img.copy(); pre[...,:3]*=pre[...,3:]/255
    s=(pre[iy,ix]*(1-fx)+pre[iy,ix+1]*fx)*(1-fy)+(pre[iy+1,ix]*(1-fx)+pre[iy+1,ix+1]*fx)*fy; s*=ok[...,None]
    H,W=(y1-y0)*Z,(x1-x0)*Z; s=s.reshape(H,SS,W,SS,4).mean((1,3))
    if Z>1: return s
    al_=s[...,3:]; rgb=np.where(al_>1,s[...,:3]*255/np.maximum(al_,1),0); return np.dstack([rgb,al_]),x0,y0
# Large puddles are the same pictures drawn two or four times as large, and the game smooths them then: their edges got blurred. So the picture of a puddle is
# made so that it is as near as can be to the real one after it was drawn twice as large. Its own edge gets as sharp as its pixels allow.
def twice(t):
    p=np.pad(t,((1,1),(1,1),(0,0)),'edge'); h,w=t.shape[:2]; y=(np.arange(h*2)+.5)/2+.5; x=(np.arange(w*2)+.5)/2+.5; j=y.astype(int); i=x.astype(int); g=(y-j)[:,None,None]; f=(x-i)[None,:,None]
    a=p[j]*(1-g)+p[j+1]*g; return a[:,i]*(1-f)+a[:,i+1]*f
# steep: puddles on hard ground end with a clear edge, how steep it is there.
STEEP=2.0
def sharp(img,al,ac,ang,steep=None):
    p,x0,y0=turn(img,al,ac,ang); h,w=p.shape[:2]; want=turn(img,al,ac,ang,2,2,(x0,y0,x0+w,y0+h)).astype(np.float32); t=p.astype(np.float32).copy(); t[...,:3]*=t[...,3:]/255
    for _ in range(14):
        d=(want-twice(t)); t=np.clip(t+1.5*d.reshape(h,2,w,2,4).mean((1,3)),0,255); t[...,:3]=np.minimum(t[...,:3],t[...,3:])
    if steep:
        a=t[...,3]; top=max(1,np.percentile(a[a>2],99.5)) if (a>2).any() else 1; b=np.where(a>top*.98,a,top*np.clip((a/top-.5)*steep+.5,0,1)); t[...,:3]=t[...,:3]/np.maximum(a,1)[...,None]*b[...,None]; t[...,3]=b
    a=t[...,3:]; return np.dstack([np.where(a>1,t[...,:3]*255/np.maximum(a,1),0),a]),x0,y0
# One picture turned: kind, size, shape, direction, cell.
def make(key):
    k,si,s,a,c=key; d=KINDS[k]; al,ac=d['sizes'][si]; ang=a*2*math.pi/d['dirs']
    return key,turn(cell(k,s,c),al,ac,ang) if d['sheet'] else sharp(cell(k,s,c),al,ac,ang,STEEP if d['look']=='pool' and c%30!=29 else None)
def main():
    items=[]
    keys=dict.fromkeys((k,si,s,a,c(s)) for k,d in KINDS.items() for si in range(len(d['sizes'])) for s in d['shapes'] for a in range(d['dirs']) for c in d['cells'])
    with ProcessPoolExecutor(8) as ex: turnedcells=dict(ex.map(make,keys,chunksize=40))
    for k,d in KINDS.items():
      for g in d['grounds']:
        for si,(al,ac) in enumerate(d['sizes']):
            for s in d['shapes']:
                for a in range(d['dirs']):
                    ang=a*2*math.pi/d['dirs']; fr=[]
                    for c in d['cells']:
                        fr.append(turnedcells[k,si,s,a,c(s)])
                    tint=[np.array((COLOURS[g] if c in COLOURS[g] else COLOURS['all'])[c]) for c in d['cols']]
                    # cut the empty border, the same for all frames
                    m=np.max([f[0][...,3] for f in fr],0)>2; ys=np.where(m.any(1))[0]; xs=np.where(m.any(0))[0]
                    if not len(ys): ys=xs=np.array([0,1])
                    y0,y1,x0,x1=ys[0],ys[-1]+1,xs[0],xs[-1]+1
                    items.append((k,si,s-d['shapes'][0],a,[np.dstack([f[0][y0:y1,x0:x1,:3]*t,f[0][y0:y1,x0:x1,3:]]) for f,t in zip(fr,tint)],int(fr[0][1]+x0),int(fr[0][2]+y0)))
    SZ=2048; sheets=[]; order=sorted(range(len(items)),key=lambda i:-items[i][4][0].shape[0]); cur=None; place={}
    for i in order:
        fr=items[i][4]; h,w=fr[0].shape[:2]; tw=(w+1)*len(fr)
        if cur is None or cur['x']+tw>SZ:
            if cur is not None: cur['y']+=cur['h']+1; cur['x']=0; cur['h']=h
            if cur is None or cur['y']+h>SZ: cur=dict(img=np.zeros((SZ,SZ,4),np.uint8),x=0,y=0,h=h); sheets.append(cur)
        for j,f in enumerate(fr): al_=np.round(f[...,3:]/3)*3; cur['img'][cur['y']:cur['y']+h,cur['x']+j*(w+1):cur['x']+j*(w+1)+w]=np.round(np.dstack([f[...,:3]*al_/255,al_]))
        place[i]=(len(sheets)-1,cur['x'],cur['y'],w,h); cur['x']+=tw; cur['h']=max(cur['h'],h)
    os.makedirs(OUT,exist_ok=True)
    for n,s in enumerate(sheets):
        # The floor of the game is drawn with colours that are multiplied by their alpha already. It does that itself for its own
        # tiles when it loads them, but not for the pictures of a mod, so it is done here.
        out=s['img']
        p=os.path.join(OUT,'RB_floor_%d.png'%n); Image.fromarray(out).save(p,optimize=True); print(p,os.path.getsize(p)//1024,'KB')
    lines=['-- Made by tools/turned.py: where each turned picture is. Sheet, x, y, width, height of its first frame (the others stand to the','-- right of it, one pixel apart), and its place from the middle of the mark in pixels.','require "RealisticBlood/RB_Core"','',
      '-- The colours of blood on both kinds of ground, and of the bits of flesh.','RealisticBlood.COLOURS = {']+['    %s = { %s },'%(g,', '.join('%s = { %g, %g, %g }'%((n,)+c) for n,c in v.items())) for g,v in COLOURS.items()]+['}','','RealisticBlood.TURNED = {']
    for k,d in KINDS.items():
        lines.append('    %s = { grounds = '%k+str(len(d['grounds']))+', shapes = %d, dirs = %d, frames = %d, sizes = { %s }, at = {'%(len(list(d['shapes'])),d['dirs'],len(d['cells']),', '.join('{ %.4f, %.4f }'%s for s in d['sizes'])))
        row=[]
        for i,it in enumerate(items):
            if it[0]==k: row.append('%d,%d,%d,%d,%d,%d,%d'%(place[i]+(it[5],it[6])))
        for i in range(0,len(row),6): lines.append('        '+', '.join(row[i:i+6])+',')
        lines.append('    } },')
    lines.append('}'); lines.append('RealisticBlood.TURNED_SHEETS = %d'%len(sheets)); open(LUA,'w').write('\n'.join(lines)+'\n')
    print(len(items),'pictures',len(sheets),'sheets')
if __name__=='__main__': main()
