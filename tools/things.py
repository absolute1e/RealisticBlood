# Measures the furniture of the game for the mod: how high the top of each tile is, how far it reaches, and whether one can look through under it. From the depth maps of the installed game;
# only these numbers go into the mod. things.py GAME/media TILES.txt OUT/RB_Things.lua   (TILES.txt: properties of all tiles, one a line: name | key=value; ...)
import re,os,sys,collections,numpy as np
from PIL import Image
G,TILES,OUT=sys.argv[1:4]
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
        q=lambda a,p:float(np.percentile(a[side],p)); return tuple(int(round(min(1,max(0,b))*16)) for b in (q(x,2),q(x,98),q(y,2),q(y,98)))+(int(round(min(1,q(z,99))*64)),0,0)
    h,e=np.histogram(z[flat],np.arange(.05,1,.02)); h=h+np.roll(h,-1); k=int(np.argmax(h[:-1])); top=flat&(z>=e[k])&(z<e[k+2])
    if top.sum()<240: return None
    H=float(np.median(z[top])); q=lambda a,p:float(np.percentile(a[top],p)); box=[max(0,q(x,1)),min(1,q(x,99)),max(0,q(y,1)),min(1,q(y,99))]
    if min(box[1]-box[0],box[3]-box[2])<.18: return None
    side=side&(z<H-.05); cols=max(1,(np.isfinite(v)&here).any(0).sum()); closed=side.sum()/(cols*max(4,(H-.09)*192))
    if np.nanmin(z[here&np.isfinite(v)])>.25: return None      # it hangs on a wall
    fill=top.sum()/max(1,(box[1]-box[0])*(box[3]-box[2])*4096)
    return tuple(int(round(b*16)) for b in box)+(int(round(H*64)),int(closed<.45),int(fill<.84))
shapes={}; sets=collections.defaultdict(dict); why=collections.Counter()
for n,p in T.items():
    s,_,i=n.rpartition('_')
    if not i.isdigit() or SKIP.search(s) or BAD&set(p): continue
    if not({'solid','solidtrans','IsTable','bed','Surface','container','IsMoveAble'}&set(p)): continue
    r=measure(n,bool({'solid','solidtrans'}&set(p)))
    if not r: why[s]+=1; continue
    sets[s][int(i)]=shapes.setdefault(r,len(shapes))
C='0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'
assert len(shapes)<62*62
L=['-- Made by tools/things.py: the tops of furniture, measured from the depth maps of the game. Each shape: from and to in x and in y (sixteenths of a tile), height (64ths of a floor), 1 if one',
   '-- can look through under it, 1 if it is round. A set of tiles: two letters for each tile, the number of its shape, ".." for none.','require "RealisticBlood/RB_Core"','','RealisticBlood.THINGS = {','    shapes = {']
S=['{ %d, %d, %d, %d, %d, %d, %d }'%r for r in shapes]
for i in range(0,len(S),8): L.append('        '+', '.join(S[i:i+8])+',')
L+=['    },','    sets = {']
for s in sorted(sets):
    m=max(sets[s]); L.append('        %s = "%s",'%(s,''.join(C[sets[s][i]//62]+C[sets[s][i]%62] if i in sets[s] else '..' for i in range(m+1))))
L+=['    },','}']; open(OUT,'w',newline='\n').write('\n'.join(L)+'\n')
print('shapes',len(shapes),'tiles',sum(map(len,sets.values())),'sets',len(sets),'bytes',os.path.getsize(OUT)); print('without a top:',why.most_common(12))
for n in 'furniture_tables_high_01_16 furniture_tables_high_01_0 furniture_seating_indoor_01_0 furniture_seating_indoor_01_8 furniture_seating_indoor_02_0 furniture_seating_indoor_02_1 furniture_bedding_01_0 furniture_storage_01_48 fixtures_counters_01_0 appliances_refrigeration_01_0 furniture_storage_01_0'.split(): print(n,measure(n))