# compositor with a depth buffer, depth = x + y + 2z (bigger = nearer), as in the game
import sys,re,math,os,numpy as np
from PIL import Image,ImageDraw
SS=2
NOFLOOR=0
# In the depth maps of the game the face of a wall is this much nearer (as x + y + 2z) than the edge of its tile, and a window. 0: no walls in the way.
WALL_NEAR,WINDOW_NEAR=.146,.255
TEX={}
# The depth map of a tile of the game (tools/portable/things/depth_NAME.png, made by things_depth.py), as x + y + 2z from the corner of the tile; nan where there is none.
DM={}
def depthmap(n):
    if n not in DM:
        p='../portable/things/depth_%s.png'%n; DM[n]=None
        if os.path.exists(p): a=np.asarray(Image.open(p)).astype(float); DM[n]=np.where(a[...,3]>0,(255-a[...,2])/63.75,np.nan)
    return DM[n]
TP={}
TOPS={}
def topmap(n):
    # the top of a piece of furniture on its picture of 128 x 256 pixels, one pixel more on each side (RB_Things.lua, checked by eye against the sprites)
    if n not in TOPS:
        t=open('../../42/media/lua/client/RealisticBlood/RB_Things.lua').read(); C='0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'; s,_,i=n.rpartition('_'); m=re.search(r'^        %s = "(.*?)",$'%s,t[t.index('sets = {'):t.index('rugs = {')],re.M); c=m[1][int(i)*2:int(i)*2+2] if m else '..'
        im=Image.new('L',(128,256))
        if c not in('','..'):
            q=re.findall(r'\{ \d+, \d+, \d+, \d+, (\d+), \d, "([^"]*)" \}',t)[C.index(c[0])*62+C.index(c[1])]; h=int(q[0])*3; d=ImageDraw.Draw(im); p=lambda x,y:((x-y)*64+64,(x+y)*32+192-h)
            for j in range(16):
                r=q[1][j*2:j*2+2]
                if r not in('','..'): a,b=int(r[0],16)/16,(int(r[1],16)+1)/16; d.polygon([p(a,j/16),p(b,j/16),p(b,(j+1)/16),p(a,(j+1)/16)],fill=255,outline=255)
        a=np.asarray(im)>0; TOPS[n]=a|np.roll(a,1,0)|np.roll(a,-1,0)|np.roll(a,1,1)|np.roll(a,-1,1)
    return TOPS[n]
def version(t):
    # the sheets of a test build (tools/portable/build-X), for pictures of an older version; P: those of the mod now
    d='../../42' if t=='P' else '../portable/build-%s/RealisticBlood/42'%t
    if os.environ.get('MODDIR')!=d: os.environ['MODDIR']=d; TEX.clear(); TP.clear()
def tex(p):
    if p not in TEX:
        if p.startswith('thing/'):
            # sprites of the game for things with a picture: tools/portable/Grab.java takes them out, they are not in the repository
            im=Image.open('../portable/things/'+p[6:]+'.png').convert('RGBA'); two=lambda v:1<<(v-1).bit_length(); TEX[p]=Image.new('RGBA',(two(im.width),two(im.height))); TEX[p].paste(im,(0,0)); TEX[p].info['real']=im.size
            return TEX[p]
        # the texture of the game: its sides are rounded up to a power of two, and places in it are counted from there
        im=Image.open(os.environ.get('MODDIR','../../42')+'/'+p).convert('RGBA'); two=lambda v:1<<(v-1).bit_length(); TEX[p]=Image.new('RGBA',(two(im.width),two(im.height))); TEX[p].paste(im,(0,0))
    return TEX[p]
COL=dict(Ceramic=(176,172,162),Wood=(133,97,62),Concrete=(118,116,110),Grass=(72,92,44),Carpet=(96,104,128),Sand=(178,158,112),Dirt=(104,82,56),Snow=(222,228,236),Gravel=(120,114,104),Metal=(130,134,140),Tiles=(38,43,47))
def render(path,size=(620,400),scale=1.0,center=None,actors=True,depth=True,probe=None):
    L=[l.split() for l in open(path)]
    if center is None:
        a=[l for l in L if l[0]=='A']; center=(float(a[-1][2]),float(a[-1][3])) if a else (100,100.5)
    W,H=size[0]*SS,size[1]*SS; cx=(center[0]-center[1])*64; cy=(center[0]+center[1])*32; k=SS*scale
    px,py=np.meshgrid(np.arange(W),np.arange(H)); X=(px+.5-W/2)/k+cx; Y=(py+.5-H/2)/k+cy
    rgb=np.zeros((H,W,3)); Z=np.full((H,W),-1e9)
    def plane(mask,z,col):
        m=mask&(z>=Z-1e-6); Z[m]=z[m]; rgb[m]=col if not isinstance(col,np.ndarray) else col[m]
    # floor
    fx=(Y/32+X/64)/2; fy=(Y/32-X/64)/2; ix=np.floor(fx).astype(int); iy=np.floor(fy).astype(int)
    default=[l[1] for l in L if l[0]=='F'][0]; mats={tuple(map(int,l[1].split(',')))[:2]:l[2] for l in L if l[0]=='M'}
    col=np.zeros((H,W,3)); col[:]=COL[default]
    for (a,b),m in mats.items(): col[(ix==a)&(iy==b)]=COL[m]
    rng=np.random.RandomState(1); g=rng.randint(-9,10,(256,256))
    col+=g[(fx*24).astype(int)%256,(fy*24).astype(int)%256][...,None]
    if default in('Ceramic','Concrete','Wood'):
        q=(.25 if default=='Ceramic' else .125 if default=='Wood' else 1)
        e=(np.mod(fy,q)<.012)| ((np.mod(fx,q)<.012) if default!='Wood' else False); col[e]*=.84
    if default=='Tiles': col[(np.mod(Y,16)<1.2)|(np.mod(X,32)<1.2)]=150
    plane(np.ones((H,W),bool),fx+fy,col)
    def wall(ax,x,y,h0,h1,c,hatch=None):
        # ax W: plane x=const from y..y+1 ; N: plane y=const from x..x+1
        if ax=='W': u=x-X/64; z=((x+u)*32-Y)/192; m=(u>=y)&(u<=y+1); d=x+u+2*z+WALL_NEAR; f=u-y
        else: u=y+X/64; z=((y+u)*32-Y)/192; m=(u>=x)&(u<=x+1); d=y+u+2*z+WALL_NEAR; f=u-x
        m&=(z>=h0)&(z<=h1)
        if hatch: m&=hatch(f,z)
        plane(m,d,c)
    meshf=lambda f,z:(np.mod(f*10+z*24,1)<.12)|(np.mod(f*10-z*24,1)<.12)|(f<.04)|(z>.77)
    wiref=lambda f,z:(f<.06)|(np.abs(np.mod(z,.11)-.05)<.008)
    for l in L:
        if l[0]=='W': m=re.match(r'([WN])(\d+),(\d+)',l[1]); wall(m[1],int(m[2]),int(m[3]),0,1.0,(196,190,172) if m[1]=='N' else (176,170,152))
        elif l[0]=='K':
            m=re.match(r'([WN])(\d+),(\d+)',l[1]); a=(m[1],int(m[2]),int(m[3])); K=l[2]
            if K=='door': wall(*a,0,.97,(150,112,74),lambda f,z:(f>.1)&(f<.9)&(z<.85)); wall(*a,0,.97,(196,190,172),lambda f,z:~((f>.1)&(f<.9)&(z<.85)))
            if K=='mesh': wall(*a,0,.8,(150,155,160),meshf)
            elif K=='wire': wall(*a,0,.33,(120,100,75),wiref)
            elif K=='wood': wall(*a,0,.8,(140,104,66))
            elif K=='low': wall(*a,0,.33,(140,104,66))
            elif K=='frame': wall(*a,0,.97,(196,190,172),lambda f,z:~((f>.18)&(f<.82)&(z>.3)&(z<.8)))
        elif l[0]=='Q':
            x0,y0,x1,y1=map(int,l[1].split(',')); s=(Y+192)/32; rx=(s+X/64)/2; ry=(s-X/64)/2; plane((rx>=x0)&(rx<x1)&(ry>=y0)&(ry<y1),s+2,(96,58,48))
        elif l[0]=='T':
            x,y,_=map(int,l[1].split(',')); h=float(l[2])/96; wall('W',x+1,y,0,h,(80,54,32)); wall('N',x,y+1,0,h,(96,66,40)); s=(Y+192*h)/32; rx=(s+X/64)/2; ry=(s-X/64)/2; plane((rx>=x)&(rx<x+1)&(ry>=y)&(ry<y+1),s+2*h,(140,100,62))
    def P(x,y,z=0): return (((x-y)*64-cx)*k+W/2,((x+y)*32-z*192-cy)*k+H/2)
    def shape(f,c,d):
        im=Image.new('L',(W,H)); f(ImageDraw.Draw(im)); plane(np.asarray(im)>0,d,c)
    Hs=np.linspace(0,.13,40)
    def body(x,y,ang,front,again=False):
        s=1 if front else -1; ca,sa=math.cos(ang),math.sin(ang)
        f=lambda t,o,h:np.array([x+s*t*ca-o*sa,y+s*t*sa+o*ca,h])
        parts=[(f(-.8,.09,.06),f(-.1,.07,.09),.06,(52,54,66)),(f(-.8,-.12,.06),f(-.1,-.07,.09),.06,(52,54,66)),(f(-.1,0,.11),f(.42,0,.12),.12,(86,92,70)),(f(.35,.2,.06),f(0,.33,.04),.04,(150,140,115)),(f(.35,-.2,.06),f(.05,-.36,.04),.04,(150,140,115)),(f(.62,0,.1),f(.63,0,.1),.1,(150,140,115))]
        sx,sy=P(x,y); R=int(110*k); X0,X1,Y0,Y1=max(0,int(sx-R)),min(W,int(sx+R)),max(0,int(sy-R)),min(H,int(sy+R))
        if X0>=X1 or Y0>=Y1: return
        x_=X[Y0:Y1,X0:X1]; y_=Y[Y0:Y1,X0:X1]; best=np.full(x_.shape,-1e9); c=np.zeros(x_.shape+(3,))
        for h in Hs:
            su=(y_+192*h)/32; gx=(su+x_/64)/2; gy=(su-x_/64)/2; pt=np.stack([gx,gy,np.full(gx.shape,h*2.449)],-1)
            for A_,B_,r_,cc in parts:
                ab=B_-A_; t=np.clip(((pt-A_)@ab)/(ab@ab),0,1); q=((pt-A_-t[...,None]*ab)**2).sum(-1)<=r_*r_
                best[q]=(x+y+1.496*(su-x-y)+2.99*h+.03)[q]; c[q]=np.array(cc)*(.75+2.2*h)
        z=Z[Y0:Y1,X0:X1]; m=(best>-1e8)&(best>=z-1e-6 if not NOFLOOR or again else best>=z-NOFLOOR)
        z[m]=np.maximum(z,best)[m] if False else best[m]; rgb[Y0:Y1,X0:X1][m]=c[m]
    def actor(a):
        cls,x,y,z,ang,lying,front=a[1],*map(float,a[2:]); shirt=(70,78,92) if cls=='IsoPlayer' else (86,92,70); skin=(205,160,130) if cls=='IsoPlayer' else (150,140,115)
        if lying and cls=='body': body(x,y,ang,front)
        elif lying:
            s=1 if front else -1; f=lambda t,o:P(x+s*t*math.cos(ang)-o*math.sin(ang),y+s*t*math.sin(ang)+o*math.cos(ang),0.04)
            d=(Y+192*.05)/32+2*.05
            ln=lambda A,B,w,c:shape(lambda q:q.line([A,B],fill=255,width=int(w*k)),c,d)
            ln(f(-.8,.09),f(-.1,.07),13,(52,54,66)); ln(f(-.8,-.12),f(-.1,-.07),13,(52,54,66)); ln(f(-.1,0),f(.42,0),24,shirt); ln(f(.35,.2),f(0,.33),7,skin); ln(f(.35,-.2),f(.05,-.36),7,skin)
            h=f(.62,0); r=9*k; shape(lambda q:q.ellipse([h[0]-r,h[1]-r*.8,h[0]+r,h[1]+r*.8],fill=255),skin,d)
        else:
            zz=((x+y)*32-Y)/192; d=x+y+2*zz+.1
            b=P(x,y); a0=P(x,y,.33); t=P(x,y,.58); h=P(x,y,.67); r=8*k
            shape(lambda q:q.line([b,a0],fill=255,width=int(15*k)),(52,54,66),d); shape(lambda q:q.line([a0,t],fill=255,width=int(20*k)),shirt,d); shape(lambda q:q.ellipse([h[0]-r,h[1]-r,h[0]+r,h[1]+r],fill=255),skin,d)
    # the parts of the floor: each pixel belongs to one tile, whose floor is drawn last there
    wx=(px+.5-W/2)/k+cx; wy=(py+.5-H/2)/k+cy; gx=(wx/64+wy/32)/2; gy=(wy/32-wx/64)/2; ox,oy=np.floor(gx),np.floor(gy)
    def pieces(kind):
      for l in L:
        if l[0]!=kind: continue
        u,v,w,h,tx_,ty_,tz_,sx,sy,r,g_,b,a,lr,lg,lb,*wh=map(float,l[2:]); zm=wh[1] if len(wh)>1 else 1; PX=(tx_-ty_)*64-64+sx; PY=(tx_+ty_)*32-192-tz_*192+sy
        X0,X1=max(0,int((PX-cx)*k+W/2)-1),min(W,int((PX+w*zm-cx)*k+W/2)+2); Y0,Y1=max(0,int((PY-cy)*k+H/2)-1),min(H,int((PY+h*zm-cy)*k+H/2)+2)
        if X0>=X1 or Y0>=Y1: continue
        if l[1] not in TP: TP[l[1]]=np.asarray(tex(l[1])).astype(float)
        T=TP[l[1]]; qx=(wx[Y0:Y1,X0:X1]-PX)/zm; qy=(wy[Y0:Y1,X0:X1]-PY)/zm
        ins=(qx>=0)&(qx<w)&(qy>=0)&(qy<h)&((ox[Y0:Y1,X0:X1]==tx_)&(oy[Y0:Y1,X0:X1]==ty_) if not(wh and wh[0]) else (gx[Y0:Y1,X0:X1]<=tx_+1)&(gy[Y0:Y1,X0:X1]<=ty_+1))
        ui=np.clip(np.floor(qx+u).astype(int),0,2047); vi=np.clip(np.floor(qy+v).astype(int),0,2047); t=T[vi,ui]*ins[...,None]
        if zm>1:
            # drawn larger than it is: the game smooths between the pixels
            fx_=qx+u-.5; fy_=qy+v-.5; ui=np.clip(np.floor(fx_).astype(int),0,2046); vi=np.clip(np.floor(fy_).astype(int),0,2046); fx_=np.clip(fx_-ui,0,1)[...,None]; fy_=np.clip(fy_-vi,0,1)[...,None]
            t=((T[vi,ui]*(1-fx_)+T[vi,ui+1]*fx_)*(1-fy_)+(T[vi+1,ui]*(1-fx_)+T[vi+1,ui+1]*fx_)*fy_)*ins[...,None]
        t=t*(Z[Y0:Y1,X0:X1]<=(gx+gy)[Y0:Y1,X0:X1]+.02)[...,None]
        A=t[...,3:]/255*a; rgb[Y0:Y1,X0:X1]=rgb[Y0:Y1,X0:X1]*(1-A)+t[...,:3]*np.array([r*lr,g_*lg,b*lb])*a
    def sprite(name,x,y,z,ox_,oy_):
        # a sprite of the game in its place: its colours and strength on the screen
        T=tex('thing/'+name); sw,sh=T.info['real']; T=np.asarray(T).astype(float); PX=(x-y)*64-64+ox_; PY=(x+y)*32-192-z*192+oy_
        X0,X1=max(0,int((PX-cx)*k+W/2)-1),min(W,int((PX+sw-cx)*k+W/2)+2); Y0,Y1=max(0,int((PY-cy)*k+H/2)-1),min(H,int((PY+sh-cy)*k+H/2)+2)
        if X0>=X1 or Y0>=Y1: return None
        qx=wx[Y0:Y1,X0:X1]-PX; qy=wy[Y0:Y1,X0:X1]-PY; ins=(qx>=0)&(qx<sw)&(qy>=0)&(qy<sh)
        return (slice(Y0,Y1),slice(X0,X1)),T[np.clip(np.floor(qy).astype(int),0,sh-1),np.clip(np.floor(qx).astype(int),0,sw-1)]*ins[...,None]
    def cling(name,x,y,z,D):
        # what hangs on a thing, right after it: with the depth of the thing it is seen just where that is; with that of the floor it is below the surface and lost
        for l in L:
            if l[0]!='C' or l[-1]!=name or tuple(map(float,l[6:9]))!=(x,y,z): continue
            u,v,w,h=map(float,l[2:6]); sx,sy,a,zm,own=map(float,l[9:14])
            if not own: continue
            PX=(x-y)*64-64+sx; PY=(x+y)*32-192-z*192+sy; X0,X1=max(0,int((PX-cx)*k+W/2)-1),min(W,int((PX+w*zm-cx)*k+W/2)+2); Y0,Y1=max(0,int((PY-cy)*k+H/2)-1),min(H,int((PY+h*zm-cy)*k+H/2)+2)
            if X0>=X1 or Y0>=Y1: continue
            if l[1] not in TP: TP[l[1]]=np.asarray(tex(l[1])).astype(float)
            T=TP[l[1]]; qx=(wx[Y0:Y1,X0:X1]-PX)/zm; qy=(wy[Y0:Y1,X0:X1]-PY)/zm; ins=(qx>=0)&(qx<w)&(qy>=0)&(qy<h)
            dx=np.floor(wx[Y0:Y1,X0:X1]-((x-y)*64-64)).astype(int); dy=np.floor(wy[Y0:Y1,X0:X1]-((x+y)*32-192-z*192)).astype(int); inside=(dx>=0)&(dx<128)&(dy>=0)&(dy<256)
            d=np.where(inside,D[np.clip(dy,0,255),np.clip(dx,0,127)],np.nan)+x+y+2*z; ins&=np.isfinite(d)&(np.nan_to_num(d,nan=-1e9)>=Z[Y0:Y1,X0:X1]-1e-6)
            t=T[np.clip(np.floor(qy+v).astype(int),0,2047),np.clip(np.floor(qx+u).astype(int),0,2047)]*ins[...,None]*a; rgb[Y0:Y1,X0:X1]=rgb[Y0:Y1,X0:X1]*(1-t[...,3:]/255)+t[...,:3]
            if probe is not None:
                probe['laid'][Y0:Y1,X0:X1]+=t[...,3]/255
                # what lies on anything but the top: a front, a side, the shadow on the floor
                lev=topmap(name)
                probe['over'][Y0:Y1,X0:X1]+=t[...,3]/255*~lev[np.clip(dy,0,255),np.clip(dx,0,127)]
    def mapped(name,at,x,y,z):
        D=depthmap(name)
        if D is None: return None
        dx=np.floor(wx[at]-((x-y)*64-64)).astype(int); dy=np.floor(wy[at]-((x+y)*32-192-z*192)).astype(int); return D[np.clip(dy,0,255),np.clip(dx,0,127)]+x+y+2*z
    def things(writes):        # writes: the game puts their depth in. The others come after everything solid and leave none behind.
        for l in sorted((l for l in L if l[0]=='H'),key=lambda l:float(l[2])+float(l[3])+6*float(l[4])):
            if (float(l[7])==1)!=writes: continue
            x,y,z=map(float,l[2:5]); how=l[5]; al=float(l[6]); top=float(l[8])/96; got=sprite(l[1],x,y,z,float(l[9]),float(l[10]))
            if not got: continue
            at,t=got; p=wx[at]/64; Q=wy[at]
            if how=='north': row=2*y+p
            elif how=='west': row=2*x-p
            elif how=='south': row=2*(y+1)+p
            elif how=='stairsN': row=(Q-32*p+192*(z+top)+64*(y+1))/64+p
            elif how=='opened': row=2*x-p      # a door in the north wall that stands open: along the west side of the tile
            else: row=np.full(p.shape,x+y+1.)
            if how=='middle' and top>0: row=np.clip(Q/32+6*(z+top),x+y,x+y+1)
            d=row+2*(row*32-Q)/192; m=mapped(l[1],at,x,y,z)
            if m is not None: d=np.where(np.isfinite(m),m,-1e9)
            A=t[...,3]/255*al*(d>=Z[at]-1e-6)
            rgb[at]=rgb[at]*(1-A[...,None])+t[...,:3]*A[...,None]
            if writes: q=A>.3; Z[at]=np.where(q,np.maximum(Z[at],d),Z[at])
            if probe is not None: probe['over'][at]*=A<.3
            if m is not None: cling(l[1],x,y,z,depthmap(l[1]))
            if probe is not None and not(l[1].startswith('walls_') and al==1): q=(t[...,3]>170)&(A>0); probe['thing'][at]|=q
    if probe is not None: probe['thing']=np.zeros((H,W),bool); probe['blood']=np.zeros((H,W)); probe['laid']=np.zeros((H,W)); probe['over']=np.zeros((H,W))
    pieces('X')
    for l in sorted((l for l in L if l[0]=='J'),key=lambda l:float(l[2])+float(l[3])):
        ox_,oy_=next(map(int,q.split()[3:5]) for q in open('../portable/things/things.txt') if q.split()[0]==l[1]); at,t=sprite(l[1],float(l[2]),float(l[3]),float(l[4]),ox_,oy_); A=t[...,3:]/255*(Z[at]<=(gx+gy)[at]+.02)[...,None]; rgb[at]=rgb[at]*(1-A)+t[...,:3]*A
        D=depthmap(l[1]); q=mapped(l[1],at,*map(float,l[2:5]))
        if D is not None:
            on=(A[...,0]>.3)&np.isfinite(q); Z[at]=np.where(on,np.maximum(Z[at],np.nan_to_num(q,nan=-1e9)),Z[at]); cling(l[1],*map(float,l[2:5]),D)
    things(True)
    for l in L:
        if l[0]!='V': continue        # what has become a part of a wall
        u,v,w,h,PX,PY,a=map(float,l[2:]); X0,X1=max(0,int((PX-cx)*k+W/2)-1),min(W,int((PX+w-cx)*k+W/2)+2); Y0,Y1=max(0,int((PY-cy)*k+H/2)-1),min(H,int((PY+h-cy)*k+H/2)+2)
        if X0>=X1 or Y0>=Y1: continue
        if l[1] not in TP: TP[l[1]]=np.asarray(tex(l[1])).astype(float)
        T=TP[l[1]]; qx=wx[Y0:Y1,X0:X1]-PX; qy=wy[Y0:Y1,X0:X1]-PY; ins=(qx>=0)&(qx<w)&(qy>=0)&(qy<h)
        t=T[np.clip(np.floor(qy+v).astype(int),0,T.shape[0]-1),np.clip(np.floor(qx+u).astype(int),0,T.shape[1]-1)]*ins[...,None]*a; rgb[Y0:Y1,X0:X1]=rgb[Y0:Y1,X0:X1]*(1-t[...,3:]/255)+t[...,:3]
    U={(int(float(l[1])),int(float(l[2]))) for l in L if l[0]=='U'}
    if U:
        m=np.isin(ox*100000+oy,[a*100000.+b for a,b in U]); tuft=np.random.RandomState(4).rand(160,160)[(wy/7).astype(int)%160,(wx/2).astype(int)%160]>.45; rgb[m&tuft]=(96,118,52)
    if actors:
        for l in L:
            if l[0]=='A': actor(l)
    hidden=0; tot=0
    def windows():
        # drawn after the opaque things and what the mod draws with them: a white frame, and glass that can be seen through
        for l in L:
            if l[0]!='K' or len(l)<4 or l[3]=='-': continue
            m=re.match(r'([WN])(\d+),(\d+)',l[1]); ax,x,y=m[1],int(m[2]),int(m[3])
            if ax=='W': u=x-X/64; z=((x+u)*32-Y)/192; f=u-y; d=x+u+2*z
            else: u=y+X/64; z=((y+u)*32-Y)/192; f=u-x; d=y+u+2*z
            into=(f>.14)&(f<.86)&(z>.26)&(z<.84); glass=(f>.21)&(f<.79)&(z>.32)&(z<.78)&~(np.abs(z-.55)<.012); v=into&(d+WINDOW_NEAR>=Z-1e-6)
            q=v&~glass; rgb[q]=(236,236,232); q=v&glass
            if l[3]=='glass': rgb[q]=rgb[q]*.55+np.array((120,135,140))*.45
            Z[v]=np.maximum(Z,d+WINDOW_NEAR)[v]
    for l in L:
        if l[0]=='O':
            things(False); windows()
            if probe is not None: probe['blood'][:]=0      # only what flies
        if l[0]=='Z':
            # the depth of a thing, without its colours
            x1,y1,x3,y3,u1,v1,u3,v3,d,cut=map(float,l[2:]); X0,X1=max(0,int((x1-cx)*k+W/2)-1),min(W,int((x3-cx)*k+W/2)+2); Y0,Y1=max(0,int((y1-cy)*k+H/2)-1),min(H,int((y3-cy)*k+H/2)+2)
            if X0>=X1 or Y0>=Y1: continue
            T=np.asarray(tex(l[1])); qx=(wx[Y0:Y1,X0:X1]-x1)/(x3-x1); qy=(wy[Y0:Y1,X0:X1]-y1)/(y3-y1); ins=(qx>=0)&(qx<1)&(qy>=0)&(qy<1)
            a=T[np.clip(((v1+qy*(v3-v1))*T.shape[0]).astype(int),0,T.shape[0]-1),np.clip(((u1+qx*(u3-u1))*T.shape[1]).astype(int),0,T.shape[1]-1),3]/255
            q=ins&(a>cut)&(d>=Z[Y0:Y1,X0:X1]-1e-6); Z[Y0:Y1,X0:X1][q]=d; continue
        if l[0]=='B': body(float(l[1]),float(l[2]),float(l[4]),float(l[5])==1,True)
        if l[0]=='Y':
            v=list(map(float,l[2:])); xs=[(q-cx)*k+W/2 for q in v[0:8:2]]; ys=[(q-cy)*k+H/2 for q in v[1:8:2]]; r,g_,b,a=v[8:12]; us=v[12:20:2]; vs=v[13:21:2]; d=v[20]
            X0,X1=max(0,int(min(xs))-1),min(W,int(max(xs))+2); Y0,Y1=max(0,int(min(ys))-1),min(H,int(max(ys))+2)
            if X0>=X1 or Y0>=Y1: continue
            M=np.array([[xs[i],ys[i],1] for i in range(4)])
            if abs(sum(xs[i]*ys[(i+1)%4]-xs[(i+1)%4]*ys[i] for i in range(4)))<1e-6: continue
            cu=np.linalg.lstsq(M,np.array(us[:4]),rcond=None)[0]; cv=np.linalg.lstsq(M,np.array(vs[:4]),rcond=None)[0]; xx=px[Y0:Y1,X0:X1]+.5; yy=py[Y0:Y1,X0:X1]+.5
            ins=np.ones(xx.shape,bool); ar=sum(xs[i]*ys[(i+1)%4]-xs[(i+1)%4]*ys[i] for i in range(4)); sg=1 if ar>0 else -1
            for i in range(4):
                j=(i+1)%4; ex,ey=xs[j]-xs[i],ys[j]-ys[i]
                if abs(ex)+abs(ey)<1e-6: continue
                c=sg*(ex*(yy-ys[i])-ey*(xx-xs[i])); ins&=(c>=0) if (ey*sg>0 or (ey==0 and ex*sg<0)) else (c>0)
            if l[1] not in TP:
                q=np.asarray(tex(l[1])).astype(float)
                TP[l[1]]=q
            T=TP[l[1]]; h_,w_=T.shape[:2]; uu=(cu[0]*xx+cu[1]*yy+cu[2])*w_-.5; vv=(cv[0]*xx+cv[1]*yy+cv[2])*h_-.5
            ui=np.clip(np.floor(uu).astype(int),0,w_-2); vi=np.clip(np.floor(vv).astype(int),0,h_-2); fu=np.clip(uu-ui,0,1)[...,None]; fv=np.clip(vv-vi,0,1)[...,None]
            t=(T[vi,ui]*(1-fu)+T[vi,ui+1]*fu)*(1-fv)+(T[vi+1,ui]*(1-fu)+T[vi+1,ui+1]*fu)*fv
            A=t[...,3:]/255*a*ins[...,None]
            if depth: A=A*(d>=Z[Y0:Y1,X0:X1]-1e-6)[...,None]
            if probe is not None and not('RB_floor' in l[1] or 'RB_trail' in l[1]): probe['blood'][Y0:Y1,X0:X1]=np.maximum(probe['blood'][Y0:Y1,X0:X1],A[...,0])
            if 'RB_haze' in l[1]:      # 774: the ground times the picture, 1: added
                c=t[...,:3]/255*np.array([r,g_,b])*(A>0); rgb[Y0:Y1,X0:X1]=(rgb[Y0:Y1,X0:X1]*c if v[21]==774 else c*255)+rgb[Y0:Y1,X0:X1]*(1-A); continue
            if 'RB_floor' in l[1] or 'RB_trail' in l[1]: rgb[Y0:Y1,X0:X1]=rgb[Y0:Y1,X0:X1]*(1-A)+t[...,:3]*np.array([r,g_,b])*(A>0); continue
            rgb[Y0:Y1,X0:X1]=rgb[Y0:Y1,X0:X1]*(1-A)+np.clip(t[...,:3]*np.array([r,g_,b]),0,255)*A
            continue
        if l[0]!='D': continue
        p,sx,sy,x,y,r,g_,b,a,d=l[1],*map(float,l[2:]); t=tex(p); x-=t.width*sx/2; y-=t.height*sy
        w,h=max(1,round(t.width*sx*k)),max(1,round(t.height*sy*k)); t=np.asarray(t.resize((w,h),Image.BILINEAR)).astype(float)
        x0=int(round((x-cx)*k+W/2)); y0=int(round((y-cy)*k+H/2)); X0,Y0=max(0,x0),max(0,y0); X1,Y1=min(W,x0+w),min(H,y0+h)
        if X0>=X1 or Y0>=Y1: continue
        t=t[Y0-y0:Y1-y0,X0-x0:X1-x0]; A=t[...,3:]/255*a
        if depth:
            v=(d>=Z[Y0:Y1,X0:X1]-1e-6)[...,None]; tot+=A.sum(); A=A*v; hidden+=A.sum()
        rgb[Y0:Y1,X0:X1]=rgb[Y0:Y1,X0:X1]*(1-A)+np.clip(t[...,:3]*np.array([r,g_,b]),0,255)*A
    return Image.fromarray(rgb.clip(0,255).astype('uint8')).resize(size,Image.LANCZOS)
if __name__=='__main__':
    names=sys.argv[2:]; cols=min(3,len(names)); ims=[]
    for n in names:
        n,*o=n.split('@'); kw={}
        if o and o[0]: kw['scale']=float(o[0])
        if len(o)>1: kw['center']=tuple(map(float,o[1].split(',')))
        im=render('shots/%s.txt'%n,**kw); ImageDraw.Draw(im).text((8,6),n,fill=(255,255,255)); ims.append(im)
    r=(len(ims)+cols-1)//cols; sheet=Image.new('RGB',(620*cols,400*r))
    for i,m in enumerate(ims): sheet.paste(m,(620*(i%cols),400*(i//cols)))
    sheet.save(sys.argv[1])
