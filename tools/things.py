# Measures the furniture of the game for the mod: how high the top of each tile is, how far it reaches, and whether one can look through under it. From the depth maps of the installed game;
# only these numbers go into the mod. things.py GAME/media TILES.txt OUT/RB_Things.lua PICTURES
# TILES.txt: properties of all tiles, one a line: name | key=value; ...   PICTURES: folder with the sprites and things.txt (Grab.java); several counters share one rough depth map, so what is top is read from the picture there.
import re,os,sys,collections,numpy as np
from PIL import Image
G,TILES,OUT,PICS=sys.argv[1:5]
A={}
for l in open(G+'/tileDepthTextureAssignments.txt',encoding='utf-8',errors='replace'):
    m=re.match(r'\s*(\S+) = (\S+?),?\s*$',l)
    if m: A[m[1]]=m[2]
T={}
for l in open(TILES,encoding='utf-8',errors='replace'):
    n,_,p=l.partition('|'); T[n.strip()]=dict(q.strip().partition('=')[::2] for q in p.split(';') if q.strip())
sheets={}
def depth(name):
    name=A.get(name,name); s,_,i=name.rpartition('_')
    if s not in sheets:
        f=G+'/depthmaps/DEPTH_%s.png'%s; sheets[s]=np.asarray(Image.open(f).convert('RGBA')) if os.path.exists(f) else None
    q=sheets[s]; i=int(i)
    if q is None: return None
    c=q[i//8*256:i//8*256+256,i%8*128:i%8*128+128]
    return np.where(c[...,3]>0,c[...,2].astype(float),np.nan) if c.shape[:2]==(256,128) and c[...,3].any() else None
yy,xx=np.mgrid[0:256,0:128]; Y=(yy+.5-192)/32; X=(xx+.5-64)/64
SKIP=re.compile(r'wall|roof|stairs|fenc|_doors|window|curtain|floor|vegetation|^e_|^f_|^d_|blends|street|overlay|trash|rugs|vehicles|burnt|sign|poster|pylon|tower|tree|sheet|damaged|brokenglass|water|industry_railroad|gates',re.I)
BAD={'attachedN','attachedS','attachedE','attachedW','attachedCeiling','WallOverlay','FloorOverlay','attachedFloor','solidfloor','WallN','WallW','WallNW','WallNTrans','WallWTrans','cutN','cutW','HoppableN','HoppableW','doorN','doorW','windowN','windowW','tree','vegitation','water','TileOverlay'}
PLACE={l.split()[0]:list(map(int,l.split()[1:])) for l in open(PICS+'/things.txt')}
def picture(n):
    if n not in PLACE: return None
    w,h,ox,oy,fw,fh=PLACE[n]
    if (fw,fh)!=(128,256): return None
    f=Image.new('RGBA',(128,256)); f.paste(Image.open('%s/%s.png'%(PICS,n)).convert('RGBA'),(ox,oy)); return np.asarray(f).astype(int)
def grow(ok,seed):
    # the part of ok that hangs together with seed
    r=seed&ok
    while True:
        q=r.copy(); q[1:]|=r[:-1]; q[:-1]|=r[1:]; q[:,1:]|=r[:,:-1]; q[:,:-1]|=r[:,1:]; q&=ok
        if (q==r).all(): return r
        r=q
ROUGH=[]
def seen(n,top,s):
    # top: what the depth map says is top. Returns what of it really is in the picture.
    p=picture(n)
    if p is None: return top
    solid=top&(p[...,3]>200)
    if solid.sum()>=.94*top.sum(): return solid
    # the map is too large for the picture: from its middle on as far as the colour is the same; a front is darker or has a line before it
    ROUGH.append(n); sm=p[...,:3].astype(float); sm=(sm+np.roll(sm,1,1)+np.roll(sm,-1,1))/3
    ys,xs=np.where(solid)
    if len(ys)<200: return solid&False
    lo=np.percentile(s[solid],45); back=solid&(s<=lo); ref=np.median(sm[back],0); r=solid&False
    for far in(15,24,34):
        like=solid&(np.abs(sm-ref).max(-1)<far); r=grow(like,like&back)
        if r.sum()>.5*solid.sum(): break
    # small specks and scratches inside belong to it
    for _ in range(2): q=r.copy(); q[1:-1,1:-1]|=(r[:-2,1:-1].astype(int)+r[2:,1:-1]+r[1:-1,:-2]+r[1:-1,2:]>=3)&solid[1:-1,1:-1]; r=q
    return r
def measure(n,solid=False):
    v=depth(n)
    if v is None: return None
    N=(255-v)/63.75; z=(N-Y)/8; s=Y+6*z; x=(s+X)/2; y=(s-X)/2
    dv=np.full(v.shape,np.nan); dv[1:-1]=(v[2:]-v[:-2])/2
    here=(x>-.06)&(x<1.06)&(y>-.06)&(y<1.06); flat=(dv<-1.2)&(dv>-2.9)&here&(z>.07)&(z<.95)
    side=(dv>.2)&here&(z>.04)&(z<1.05)
    if flat.sum()<260:
        # shelves and the like, whose top cannot be seen: only their sides
        if not solid or side.sum()<1500 or np.nanmin(z[here&np.isfinite(v)])>.25: return None
        q=lambda a,p:float(np.percentile(a[side],p)); return tuple(int(round(min(1,max(0,b))*16)) for b in (q(x,2),q(x,98),q(y,2),q(y,98)))+(int(round(min(1,q(z,99))*64)),0,'')
    h,e=np.histogram(z[flat],np.arange(.05,1,.02)); h=h+np.roll(h,-1); k=int(np.argmax(h[:-1])); top=flat&(z>=e[k])&(z<e[k+2])
    if top.sum()<240: return None
    top=seen(n,top,s)
    if top.sum()<200: return None
    H=float(np.median(z[top])); q=lambda a,p:float(np.percentile(a[top],p)); box=[max(0,q(x,1)),min(1,q(x,99)),max(0,q(y,1)),min(1,q(y,99))]
    if min(box[1]-box[0],box[3]-box[2])<.18: return None
    side=side&(z<H-.05); cols=max(1,(np.isfinite(v)&here).any(0).sum()); closed=side.sum()/(cols*max(4,(H-.09)*192))
    if np.nanmin(z[here&np.isfinite(v)])>.25: return None      # it hangs on a wall
    # which 16ths of the tile are wholly top: for each row (y) the longest run from .. to (x), as two hex digits
    c=np.zeros((16,16),int); i=np.floor(x[top]*16).astype(int); j=np.floor(y[top]*16).astype(int); k=(i>=0)&(i<16)&(j>=0)&(j<16); np.add.at(c,(j[k],i[k]),1); full=c>=12; rows=''
    for r in full:
        best=(0,0); a=0
        while a<16:
            b=a
            while b<16 and r[b]: b+=1
            if b-a>best[1]-best[0]: best=(a,b)
            a=b+1
        rows+='%x%x'%(best[0],best[1]-1) if best[1] else '..'
    return tuple(int(round(b*16)) for b in box)+(int(round(H*64)),int(closed<.45),rows)
shapes={}; sets=collections.defaultdict(dict); why=collections.Counter()
for n,p in T.items():
    s,_,i=n.rpartition('_')
    if not i.isdigit() or SKIP.search(s) or BAD&set(p): continue
    if not({'solid','solidtrans','IsTable','bed','Surface','container','IsMoveAble'}&set(p)): continue
    r=measure(n,bool({'solid','solidtrans'}&set(p)))
    if not r: why[s]+=1; continue
    sets[s][int(i)]=shapes.setdefault(r,len(shapes))
# rugs: which part of its tile each one covers, from its picture; they are rectangles on the map
rugs=collections.defaultdict(dict)
for n,p in T.items():
    if p.get('MoveType')!='FloorRug' or 'trash' in n or 'glass' in n: continue
    q=picture(n)
    if q is None: continue
    a=q[...,3]>128; x,y=(X+Y)/2,(Y-X)/2; k=a&(x>=0)&(x<=1)&(y>=0)&(y<=1)
    if k.sum()<150: continue
    b=[np.percentile(x[k],.7),np.percentile(x[k],99.3),np.percentile(y[k],.7),np.percentile(y[k],99.3)]; s_,_,i_=n.rpartition('_')
    rugs[s_][int(i_)]=[int(round(min(1,max(0,v))*60)) for v in b]
C='0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'
assert len(shapes)<62*62
L=['-- Made by tools/things.py: the tops of furniture, measured from the depth maps of the game. Each shape: from and to in x and in y (sixteenths of a tile), height (64ths of a floor), 1 if one',
   '-- can look through under it, and which 16ths of the tile are top: for each row (y) from and to (x) as hex digits, ".." for none. A set of tiles: two letters for each tile, the number of its shape, ".." for none.','require "RealisticBlood/RB_Core"','','RealisticBlood.THINGS = {','    shapes = {']
S=['{ %d, %d, %d, %d, %d, %d, "%s" }'%r for r in shapes]
for i in range(0,len(S),8): L.append('        '+', '.join(S[i:i+8])+',')
L+=['    },','    sets = {']
for s in sorted(sets):
    m=max(sets[s]); L.append('        %s = "%s",'%(s,''.join(C[sets[s][i]//62]+C[sets[s][i]%62] if i in sets[s] else '..' for i in range(m+1))))
L+=['    },','    -- rugs, four letters for each tile: from and to in x and in y, in 60ths','    rugs = {']+['        %s = "%s",'%(k,''.join(''.join(C[q] for q in v[i]) if i in v else '....' for i in range(max(v)+1))) for k,v in sorted(rugs.items())]
L+=['    },','}']; open(OUT,'w',newline='\n').write('\n'.join(L)+'\n')
print('shapes',len(shapes),'tiles',sum(map(len,sets.values())),'sets',len(sets),'bytes',os.path.getsize(OUT)); print('rough maps:',len(ROUGH),'in',sorted({n.rpartition('_')[0] for n in ROUGH})); print('rugs',{k:len(v) for k,v in rugs.items()})
print('without a top:',why.most_common(12))
for n in 'furniture_tables_high_01_16 furniture_tables_high_01_0 furniture_seating_indoor_01_0 furniture_seating_indoor_01_8 furniture_seating_indoor_02_0 furniture_seating_indoor_02_1 furniture_bedding_01_0 furniture_storage_01_48 fixtures_counters_01_0 appliances_refrigeration_01_0 furniture_storage_01_0'.split(): print(n,measure(n))