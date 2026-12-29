# Draws every picture of the mod from noise and formulas. Nothing is taken from other games.
import numpy as np, math, sys, os
from PIL import Image
OUT=sys.argv[1]; ONLY=sys.argv[2:]; S=2
def smooth(x): x=np.clip(x,0,1); return x*x*(3-2*x)
def edt(mask):  # distance to the nearest False pixel
    h,w=mask.shape; INF=1e6
    g=np.where(mask,INF,0.0)
    ix=np.arange(w); d=(ix[:,None]-ix[None,:])**2
    g=np.min(g[:,None,:]+d[None],axis=2)
    iy=np.arange(h); d=(iy[:,None]-iy[None,:])**2
    return np.sqrt(np.min(g.T[:,None,:]+d[None],axis=2)).T
def noise(rng,h,w,cell,oct=3):
    o=np.zeros((h,w)); a=1;t=0
    for i in range(oct):
        c=max(1.5,cell/2**i); gh,gw=int(h/c)+4,int(w/c)+4
        im=Image.fromarray(rng.random((gh,gw)).astype(np.float32)).resize((int(gw*c),int(gh*c)),Image.BICUBIC)
        o+=a*np.asarray(im)[int(c):int(c)+h,int(c):int(c)+w]; t+=a; a*=.5
    o/=t; return np.clip((o-.5)*1.6+.5,0,1)
def rank(F,mask):
    r=np.zeros(F.shape); v=F[mask]
    if v.size: r[mask]=np.argsort(np.argsort(v))/max(1,v.size-1)
    return r
def down(A,L):
    h,w=A.shape; a=A.reshape(h//S,S,w//S,S).mean((1,3)); l=(A*L).reshape(h//S,S,w//S,S).mean((1,3))/np.maximum(a,1e-4)
    return a,l
class Sheet:
    # the sides must be powers of two, or the game shows the wrong parts of the sheet
    def __init__(s,name,w,h): w,h=(1<<(v-1).bit_length() for v in(w,h)); s.name,s.a,s.l=name,np.zeros((h,w)),np.zeros((h,w))
    def put(s,x,y,A,L):
        a,l=down(np.clip(A,0,1),np.clip(L,0,1)); h,w=a.shape
        a[0,:]=a[-1,:]=0; a[:,0]=a[:,-1]=0
        s.a[y:y+h,x:x+w]=a; s.l[y:y+h,x:x+w]=l
    def save(s):
        a=np.round(s.a*51)*5; l=s.l.copy(); m=s.a>0.004
        # spread the colour a little past the edge, or filtering would mix in black
        for _ in range(3):
            n=np.zeros_like(l); c=np.zeros_like(l)
            for dy,dx in((0,1),(0,-1),(1,0),(-1,0),(1,1),(-1,-1),(1,-1),(-1,1)):
                mm=np.roll(m,(dy,dx),(0,1)); n+=np.roll(l,(dy,dx),(0,1))*mm; c+=mm
            f=(~m)&(c>0); l[f]=n[f]/c[f]; m=m|f
        l=np.where(m,l,.7); l=np.round(l*31)/31
        o=np.dstack([np.round(l*255)]*3+[a]).astype(np.uint8)
        p=os.path.join(OUT,'RB_%s.png'%s.name); Image.fromarray(o).save(p,optimize=True); print(s.name,o.shape[1],o.shape[0],os.path.getsize(p)//1024,'KB',flush=True)
def erode(A,F,j,n,s): t=j/n*(1+s); return A*np.clip((F-t+s)/s,0,1)
def grid(w,h): y,x=np.mgrid[0:h*S,0:w*S]; return (x+.5)/S-w/2,(y+.5)/S-h/2
def blob(rng,X,Y,cx,cy,r,rag=.25,stretch=1,ang=0,n=7):
    u=(X-cx)*math.cos(ang)+(Y-cy)*math.sin(ang); v=-(X-cx)*math.sin(ang)+(Y-cy)*math.cos(ang); u=u/stretch
    th=np.arctan2(v,u); R=np.ones_like(th)
    for i in range(2,2+n): R+=rag/i**.6*rng.normal()*np.cos(i*th+rng.uniform(0,6.3))*.7
    return np.hypot(u,v)-r*np.clip(R,.35,1.8)
def dryluma(D,N): return np.clip(1-.42*np.exp(-(D/2.2)**2)-.22*(N-.5),.3,1)
want=lambda n: not ONLY or n in ONLY
# Shapes 0-7 are the first ones and stay as they are: saves know a mark by the number of its shape. Those from 8 on were added for more
# variety, each with a character of its own: (how far along it is thick, how wide, large blots, streaks, dots), 1 is like the first ones.
MORE=12
PLAIN=(0,1,1,1,1); CHARACTER={8:(-.9,.80,1.30,.70,.80),9:(.7,.55,.75,1.55,.95),10:(.2,1.65,1.15,.75,1.20),11:(-.2,1.10,.95,1.05,1.0)}
def along(rng,a,b,shift): return rng.beta(a*math.exp(shift*.45),b*math.exp(-shift*.45))
def lot(rng,lo,hi,times): return int(round(rng.integers(lo,hi)*times))
def lean(k,u,start,rng): return (u-start)*(.20 if k==11 else 0)     # shape 11 is heavier on one side
def at(k,j,num,cw,ch,w): c=j*num+k; n=w//cw; return (c%n)*cw,(c//n)*ch

if want('spot'):
    sh=Sheet('spot',1024,1536); X,Y=grid(64,64)
    for k in range(24):   # 0-7 and 16-19 fell from above, 8-15 and 20-23 flew in at a flat angle
        rng=np.random.default_rng(100+k); wob=(noise(rng,128,128,18)-.5)
        if k<8 or 16<=k<20:
            r=rng.uniform(13,17); d=blob(rng,X,Y,rng.uniform(-3,3),rng.uniform(-3,3),r,.34,rng.uniform(1,1.35),rng.uniform(0,3))+wob*9
            for i in range(rng.integers(2,5)): # tongues
                a=rng.uniform(0,6.3); q=r*rng.uniform(.8,1.1); d=np.minimum(d,blob(rng,X,Y,q*math.cos(a),q*math.sin(a),rng.uniform(2.5,4.5),.2,rng.uniform(1.4,2.4),a))
            for i in range(rng.integers(3,8)):
                a=rng.uniform(0,6.3); q=rng.uniform(r+5,28); d=np.minimum(d,blob(rng,X,Y,q*math.cos(a),q*math.sin(a),rng.uniform(1,2.6),.2,1.3,a))
        else: # flew in at a flat angle, along +x
            t=np.clip((X+20)/rng.uniform(34,42),0,1); c=2.5*np.sin(t*rng.uniform(2,5)+rng.uniform(0,6))*t
            w=rng.uniform(6.5,9)*np.sqrt(np.clip(t*5+.15,0,1))*np.clip(1-t**1.3,0,1)**.8
            d=np.where((X>-22)&(t<1),np.abs(Y-c)-w,9)+wob*6
            d=np.minimum(d,blob(rng,X,Y,-12,0,rng.uniform(7.5,9.5),.25,1.3))
            for i in range(rng.integers(3,7)):
                q=rng.uniform(12,26); d=np.minimum(d,blob(rng,X,Y,q,rng.normal()*(1+q*.13),rng.uniform(1.1,2.8),.2,rng.uniform(1.4,2.6)))
        A=smooth(.5-d/1.6); M=A>.5; D=edt(M)/S; N=noise(rng,128,128,14)
        F=rank(D+N*3.2,M); F=np.where(M,F,0); L=np.clip(.45+.55*np.exp(-(D/2.6)),0,1)
        for j in range(15): sh.put(*at(k,j,24,64,64,1024),erode(A*.96,F,j,15,.22),L)
        sh.put(*at(k,15,24,64,64,1024),A*.9,dryluma(D,N))
    sh.save()
if want('dab'):   # what a blow with something blunt leaves: 0-11 round and oval drops, 12-23 with a tail, no two alike, 24-31 fine dust, 32-39 blots
    sh=Sheet('dab',2048,1280); X,Y=grid(64,64); NUM=40
    for k in range(NUM):
        rng=np.random.default_rng(4100+k); wob=noise(rng,128,128,20)-.5; d=np.full(X.shape,99.)
        def add(*a): global d; d=np.minimum(d,blob(rng,X,Y,*a))
        if k<12:
            st=(1.05,1.0,1.12,1.45,1.75,1.0,1.3,2.0,1.08,1.6,1.2,1.0)[k]; r=26/st**.75*rng.uniform(.86,1); add(0,0,r,.10,st,rng.uniform(-.3,.3),5); d=d+wob*3
            for i in range((0,1,0,2,0,3,1,0,4,1,2,0)[k]): a=rng.uniform(0,6.3); add(29*math.cos(a),29*math.sin(a),rng.uniform(1.4,2.8),.15,1.2,a,3)
        elif k<24:
            q=k-12; length=(18,30,44,24,38,50,14,34,22,46,28,40)[q]; head=(11,9,7,13,10,6.5,15,8,10,9,12,7.5)[q]; bend=(0,.4,-.5,.2,-.2,.3,0,.8,-.9,-.1,.5,.1)[q]; x0=-26+head
            t=np.clip((X-x0)/length,0,1); c=bend*9*t**2; w=head*(1-t)**(.7,1.3,1.6,.9,1.1,1.4,.6,1.2,1.0,1.7,.8,1.5)[q]
            d=np.where((X>x0)&(t<1),np.abs(Y-c)-w,99.); add(x0,0,head,.14,(1,1.1,1.2,1,1.15,1.3,1,1.1,1,1.2,1.05,1.2)[q],0,5); d=d+wob*3
            for i in range((0,1,2,0,1,3,0,2,1,0,2,1)[q]): p=x0+length*rng.uniform(.8,1.15); add(min(29,p),bend*9+rng.normal()*3.5,rng.uniform(1.2,3),.2,rng.uniform(1.1,2.2),rng.normal()*.3,3)
        elif k<32:
            wide=rng.uniform(9,15); lop=rng.uniform(0,6.3)
            for i in range((9,14,22,11,17,26,8,19)[k-24]):
                a=rng.uniform(0,6.3); q=min(29,abs(rng.normal())*wide*(1+.45*math.cos(a-lop))); add(q*math.cos(a),q*math.sin(a),1.1+min(4.2,rng.exponential(1.0)),.2,rng.uniform(1,1.8),rng.uniform(0,3),3)
        else:
            for i in range(rng.integers(2,5)):
                a=rng.uniform(0,6.3); q=rng.uniform(0,11); add(q*math.cos(a),q*math.sin(a),rng.uniform(7,14),.24,rng.uniform(1,1.5),rng.uniform(0,3),6)
            d=d+wob*6
            for i in range(rng.integers(4,10)): a=rng.uniform(0,6.3); q=rng.uniform(19,29); add(q*math.cos(a),q*math.sin(a),1+min(2.6,rng.exponential(.9)),.2,rng.uniform(1,1.8),a,3)
        A=smooth(.5-d/1.6)*smooth((32-np.maximum(np.abs(X),np.abs(Y)))/1.5); M=A>.5; D=edt(M)/S; N=noise(rng,128,128,14)
        F=rank(D+N*3.2,M); F=np.where(M,F,0); L=np.clip(.45+.55*np.exp(-(D/2.6)),0,1)
        for j in range(15): sh.put(*at(k,j,NUM,64,64,2048),erode(A*.96,F,j,15,.22),L)
        sh.put(*at(k,15,NUM,64,64,2048),A*.9,dryluma(D,N))
    sh.save()
if want('speck'):
    sh=Sheet('speck',2048,1536); X,Y=grid(128,128)
    for k in range(MORE):
        ch=CHARACTER.get(k,PLAIN); rng=np.random.default_rng(200+k); d=np.full(X.shape,99.); F=np.zeros(X.shape); n=lot(rng,60,90,ch[4])
        for i in range(n):
            u=-54+along(rng,1.25,2.0,ch[0])*110; v=rng.normal()*(7+(u+54)*.17)*ch[1]+lean(k,u,-54,rng); v=np.clip(v,-55,55)
            r=1.15+rng.exponential(.7); r=min(r,4.6)*(1.12-.35*(u+54)/110); e=blob(rng,X,Y,u,v,r,.22,rng.uniform(1.1,2.5),math.atan2(v,u+75)+rng.normal()*.15,4)
            m=e<d; d=np.where(m,e,d); F=np.where(m,rng.uniform(0,.75)+np.clip(-e/r,0,1)*.25,F)
        A=smooth(.5-d/1.7); M=A>.4; F=rank(F,M)*1.0; F=np.where(M,F,0)
        L=np.where(d<-1.6,.55,.85)
        for j in range(15): sh.put(*at(k,j,MORE,128,128,2048),erode(A*.95,F,j,15,.3),L)
        sh.put(*at(k,15,MORE,128,128,2048),A*.85,np.full(X.shape,.85))
    sh.save()
if want('burst'):  # what a whole hit leaves on the floor: blots, streaks and dots in a fan from the left edge
    sh=Sheet('burst',2048,1920); X,Y=grid(192,96)
    for k in range(MORE):
        ch=CHARACTER.get(k,PLAIN); rng=np.random.default_rng(700+k); d=np.full(X.shape,99.); F=np.zeros(X.shape); W=X.shape[1]
        def add(u,v,r,rag,st,ang,n,f):
            global d,F
            e=blob(rng,X,Y,u,v,r,rag,st,ang,n); m=e<d; d=np.where(m,e,d); F=np.where(m,f+np.clip(-e/r,0,1)*.3,F)
        spread=rng.uniform(.13,.22)*ch[1]
        for i in range(lot(rng,5,9,ch[2])):   # heavy blots
            u=-62+along(rng,1.6,2.2,ch[0])*120; v=np.clip(rng.normal()*(5+(u+90)*spread*.7)+lean(k,u,-90,rng),-36,36); add(u,v,rng.uniform(2.6,5.8),.27,rng.uniform(1.5,3.2),math.atan2(v,u+95)+rng.normal()*.08,8,.7)
        for i in range(lot(rng,8,13,ch[3])):  # thin streaks
            u=-70+along(rng,1.4,1.6,ch[0])*145; v=np.clip(rng.normal()*(4+(u+90)*spread)+lean(k,u,-90,rng),-41,41); add(u,v,rng.uniform(.8,1.5),.3,rng.uniform(5,9),math.atan2(v,u+95),4,rng.uniform(.15,.5))
        for i in range(lot(rng,90,130,ch[4])):  # dots
            u=-86+along(rng,1.3,1.9,ch[0])*176; v=rng.normal()*(5+(u+90)*spread*1.15)+lean(k,u,-90,rng); v=np.clip(v,-44,44); r=min(.8+rng.exponential(.62),3.4)*(1.1-.35*(u+86)/176)
            add(u,v,r,.22,rng.uniform(1.2,3),math.atan2(v,u+95)+rng.normal()*.1,4,rng.uniform(0,.6))
        A=smooth(.5-d/1.7); M=A>.4; F=np.where(M,rank(F,M),0); L=np.where(d<-1.6,.55,.85)
        for j in range(16):
            x,y=at(k,j,MORE,192,96,2048)
            if j<15: sh.put(x,y,erode(A*.95,F,j,15,.3),L)
            else: sh.put(x,y,A*.85,np.full(X.shape,.85))
    sh.save()
if want('spray'):  # thinner than burst: what flies furthest, streaks and dots that get rarer along +x
    sh=Sheet('spray',2048,1920); X,Y=grid(192,96)
    for k in range(MORE):
        ch=CHARACTER.get(k,PLAIN); rng=np.random.default_rng(900+k); d=np.full(X.shape,99.); F=np.zeros(X.shape); spread=rng.uniform(.10,.17)*ch[1]
        def add(u,v,r,rag,st,ang,n,f):
            global d,F
            e=blob(rng,X,Y,u,v,r,rag,st,ang,n); m=e<d; d=np.where(m,e,d); F=np.where(m,f+np.clip(-e/r,0,1)*.3,F)
        for i in range(lot(rng,2,5,ch[2])):
            u=-70+along(rng,1.3,2.2,ch[0])*130; v=np.clip(rng.normal()*(6+(u+90)*spread)+lean(k,u,-90,rng),-38,38); add(u,v,rng.uniform(2,4),.27,rng.uniform(2,4),math.atan2(v,u+110),7,.7)
        for i in range(lot(rng,10,16,ch[3])):
            u=-78+along(rng,1.2,1.7,ch[0])*155; v=np.clip(rng.normal()*(6+(u+90)*spread)+lean(k,u,-90,rng),-41,41); add(u,v,rng.uniform(.75,1.4),.3,rng.uniform(4,9),math.atan2(v,u+110),4,rng.uniform(.15,.5))
        for i in range(lot(rng,45,70,ch[4])):
            u=-88+along(rng,1.2,1.6,ch[0])*176; v=np.clip(rng.normal()*(8+(u+90)*spread*1.2)+lean(k,u,-90,rng),-44,44); r=min(.75+rng.exponential(.55),3)
            add(u,v,r,.22,rng.uniform(1.3,3.2),math.atan2(v,u+110)+rng.normal()*.08,4,rng.uniform(0,.6))
        A=smooth(.5-d/1.7); M=A>.4; F=np.where(M,rank(F,M),0); L=np.where(d<-1.6,.55,.85)
        for j in range(16):
            x,y=at(k,j,MORE,192,96,2048)
            if j<15: sh.put(x,y,erode(A*.95,F,j,15,.3),L)
            else: sh.put(x,y,A*.85,np.full(X.shape,.85))
    sh.save()
if want('wall'):
    sh=Sheet('wall',2048,1536); X,Y=grid(128,128)
    for k in range(MORE):
        ch=CHARACTER.get(k,PLAIN); rng=np.random.default_rng(300+k); N1=noise(rng,256,256,46,4); N2=noise(rng,256,256,16,3); N3=noise(rng,256,256,9,2)
        a0=rng.uniform(0,3); st=rng.uniform(1.05,1.4); e=blob(rng,X,Y,0,0,1,.3,st,a0,6)+1  # uneven radius
        halo=smooth(1.15-e/rng.uniform(38,46)+(N1-.5)*1.5)*smooth((60-np.hypot(X,Y))/14)
        halo*=.16+.36*N2+.10*(N3>.62)
        core=blob(rng,X,Y,rng.uniform(-5,5),rng.uniform(-5,5),rng.uniform(11,15),.38,st,a0,8)+(N2-.5)*20+(N3-.5)*7
        for i in range(lot(rng,6,11,ch[2])): # separate blots
            a=rng.uniform(0,6.3); q=rng.uniform(17,44); core=np.minimum(core,blob(rng,X,Y,q*math.cos(a),q*math.sin(a),rng.uniform(2.6,6.5)*(1.15-q/70),.35,rng.uniform(1,1.9),a)+(N3-.5)*4)
        for i in range(lot(rng,45,75,ch[4])): # dots
            a=rng.uniform(0,6.3); q=60*rng.beta(3,2); core=np.minimum(core,blob(rng,X,Y,q*math.cos(a),q*math.sin(a),1.1+min(2.2,rng.exponential(.55)),.2,rng.uniform(1,2),a,3))
        C=smooth(.5-core/2.2); A=1-(1-C*.94)*(1-halo); M=A>.05; D=edt(C>.5)/S
        F=rank(np.where(C>.4,.45+np.clip(D/9,0,1)*.6,halo*.9)+N2*.28,M); F=np.where(M,F,0)
        L=np.where(C>.02,1-(.56*np.clip(D/3+.35,0,1))*C,1)
        for j in range(15): sh.put(*at(k,j,MORE,128,128,2048),erode(A,F,j,15,.28),L)
        sh.put(*at(k,15,MORE,128,128,2048),A*.93,np.clip(1-.25*C*np.exp(-(D/2)**2)-.2*(N2-.5),0,1))
    sh.save()
if want('run'):
    sh=Sheet('run',256,2048); X,Y=grid(32,128)
    for k in range(8):
        rng=np.random.default_rng(400+k); t=(Y+64)/128
        c=np.cumsum(rng.normal(size=16)); c=np.interp(t[:,0],np.linspace(0,1,16),(c-np.linspace(c[0],c[-1],16)))[:,None]*.9
        w=np.interp(t[:,0],np.linspace(0,1,12),np.r_[rng.uniform(4.5,6),rng.uniform(2.2,4.2,9),rng.uniform(4.2,5),5.6])[:,None]
        d=np.abs(X-c)-w; d=np.maximum(d,(Y-58)+np.abs(X-c)**2*.12); d=np.maximum(d,-(Y+63)); d=d+(noise(rng,256,64,8,2)-.5)*2.4
        A=smooth(.5-d/2.2); M=A>.4; D=edt(M)/S; F=rank(D*.5+t*3+noise(rng,256,64,12)*2.5,M); F=np.where(M,F,0)
        for j in range(15): sh.put(k*32,j*128,erode(A*.93,F,j,15,.25),.5+.5*np.exp(-D/2))
        sh.put(k*32,15*128,A*.85,dryluma(D,noise(rng,256,64,12)))
    sh.save()
if want('mist'):
    sh=Sheet('mist',1024,2048); X,Y=grid(128,128)
    for k in range(8):
        rng=np.random.default_rng(500+k); N1=noise(rng,256,256,52,4); N2=noise(rng,256,256,20,4); N3=noise(rng,256,256,5,2)
        W1,W2=(noise(rng,256,256,38,4)-.5)*70,(noise(rng,256,256,38,4)-.5)*70; iy,ix=np.mgrid[0:256,0:256]; wy,wx=np.clip(iy+W1,0,255).astype(int),np.clip(ix+W2,0,255).astype(int); N1,N2=N1[wy,wx],N2[wy,wx]
        e=(blob(rng,X,Y,rng.uniform(-4,4),rng.uniform(-4,4),1,.34,rng.uniform(1,1.4),rng.uniform(0,3),5)+1)/50
        base=1-e+(N1-.5)*1.1; rim=smooth((62-np.hypot(X,Y))/12)
        dots=np.full(X.shape,99.); when=np.zeros(X.shape)
        for i in range(60):
            a=rng.uniform(0,6.3); q=58*rng.beta(4,1.6); b=blob(rng,X,Y,q*math.cos(a),q*math.sin(a),rng.uniform(.8,1.7),.2,rng.uniform(1,1.8),a,3); m=b<dots; dots=np.where(m,b,dots); when=np.where(m,q/58+rng.uniform(-.15,.15),when)
        for j in range(16):
            t=j/15
            if t<.36: g=smooth(t/.36); th=.80-.78*g; soft=.95-.2*g; peak=.60*min(1,.6+g)
            else: g=(t-.36)/.60; th=.02+.80*g**1.1; soft=.75-.45*min(1,g); peak=.60*(1-.55*min(1,g))
            f=base+(N2-.5)*(.45+.85*max(0,(t-.3)))
            A=peak*np.clip((f-th)/soft,0,1)**1.15*(.38+.95*N2)*rim*(.8+.4*N3)
            dt=smooth(.5-dots/1.5)*np.clip((t*3.4-when)/.25,0,1)*np.clip((.96-t)/.4-when*.25,0,1)*.55
            sh.put(*at(k,j,8,128,128,1024),np.clip(1-(1-np.clip(A,0,.56))*(1-dt),0,.75),np.clip(.9-.4*dt+.2*(N1-.5),0,1))
    sh.save()
def strand(rng,X,Y,L,x0,w0,bend,drop,branch):
    # a curved string: many small discs, each with the time at which blood gets there
    n=70; s=np.linspace(0,1,n); a=np.cumsum(rng.normal(size=n)*bend); a-=np.linspace(0,a[-1]*.6,n)
    f=rng.uniform(1,2.4); a+=bend*7*np.sin(s*f*6.28+rng.uniform(0,6.28))
    px=x0+np.cumsum(np.cos(a))*L/n; py=np.cumsum(np.sin(a))*L/n; py-=py[0]
    w=w0*(1.15-.8*s)*np.clip(.35+s*14,0,1)*(1+.35*np.interp(s,np.linspace(0,1,12),rng.normal(size=12))); w=np.clip(w,w0*.42,None)
    if drop: w=np.maximum(w,w0*drop*np.exp(-((s-.95)/.05)**2))
    d=np.full(X.shape,99.); T=np.zeros(X.shape)
    def add(xs,ys,ws,ts):
        nonlocal d,T
        for x,y,r,t in zip(xs,ys,ws,ts):
            e=np.hypot(X-x,Y-y)-r; m=e<d; d=np.where(m,e,d); T=np.where(m,t,T)
    add(px,py,w,s)
    for _ in range(branch):
        i=rng.integers(12,45); q=rng.uniform(.18,.36)*L; b=a[i]+rng.choice([-1,1])*rng.uniform(.5,1); m=18
        ss=np.linspace(0,1,m); add(px[i]+np.cos(b)*q*ss,py[i]+np.sin(b+.4*ss)*q*ss,w0*(.75-.4*ss),s[i]+ss*.3)
    return d,np.clip(T,0,1)
for name,cw,ch,num,seed in(('thread',64,32,8,600),('long',128,64,8,700)):
    if not want(name): continue
    sh=Sheet(name,cw*8,ch*16); X,Y=grid(cw,ch)
    for k in range(num):
        for tryn in range(40):
            rng=np.random.default_rng(seed+k+100*tryn)
            if name=='thread': d,T=strand(rng,X,Y,rng.uniform(44,56),-cw/2+3,2.3,.045,rng.choice([0,0,1.1]),rng.integers(0,3))
            else: d,T=strand(rng,X,Y,rng.uniform(112,140),-cw/2+4,2.7,.075,1.45,rng.integers(0,3))
            A=smooth(.5-d/1.5); b=max(A[:4].max(),A[-4:].max(),A[:,-4:].max())
            if b<.02: break
        cut=np.interp(T,np.linspace(0,1,15),rng.permutation(15)/14.)  # where it tears first
        nn=noise(rng,ch*S,cw*S,7,2)
        for j in range(16):
            if j<=5: t=(j+1)/6; a=A*np.clip((t*1.04-T)/.05,0,1)
            else:
                t=(j-5)/10.5; a=A*np.clip((cut*.75+nn*.35-t*1.12+.12+.06)/.12,0,1)
            sh.put(*at(k,j,num,cw,ch,cw*8),a*.97,np.clip(.55+.5*np.clip((d+1.6)/1.6,0,1),0,1))
    sh.save()
if want('bits'):
    sh=Sheet('bits',256,32); X,Y=grid(32,16)
    for k in range(16):
        rng=np.random.default_rng(800+k); c=np.sin(X*rng.uniform(.1,.25)+rng.uniform(0,6))*1.6; t=(X+12)/24
        w=np.interp(t[0],np.linspace(0,1,7),np.r_[.2,rng.uniform(1.0,3.0,5),.4]); d=np.abs(Y-c)-w; d=np.maximum(d,np.abs(X)-rng.uniform(8,13))
        if k%3==0: d=np.minimum(d,blob(rng,X,Y,rng.uniform(8,13),rng.uniform(-3,3),1.4,.2,1.5))
        sh.put((k%8)*32,(k//8)*16,smooth(.5-d/1.5)*.95,np.clip(.6+.4*(d+1.5)/1.5,0,1))
    sh.save()
# puddles: 128 x 80 pixels = 1.16 x 0.727 tiles, the wound is at the left end
PX=128/1.16; CIRC=[]
def pool(rng,kind,k):
    X,Y=grid(128,80); u=(X+64)/PX-.05; v=Y/PX; H,W=X.shape
    k1,k2=rng.uniform(.30,.42),rng.uniform(.72,.82); end=rng.uniform(.93,1.02)
    sg=1 if k%2 else -1
    us=np.linspace(-.1,1.2,200)
    vc=sg*(rng.uniform(.04,.08)*np.sin((us-.02)*rng.uniform(4.2,6.4)+rng.uniform(-.4,.4)))+.02*np.sin(us*rng.uniform(11,17)+rng.uniform(0,6)); vc-=np.interp(0,us,vc)*np.clip(1-us*3,0,1)
    b1,b2=(rng.uniform(.155,.205),rng.uniform(.12,.17)); 
    if rng.random()<.5: b1,b2=b2,b1
    neck=rng.uniform(.05,.08); st=rng.uniform(.027,.036)
    pts=[(-.03,st*.6),(0,st),(.10,st*1.1),(k1-.14,.06),(k1,b1),((k1+k2)/2-.02,neck),((k1+k2)/2+.03,neck),(k2,b2),(k2+.1,b2*.8),(end,.0),(end+.2,-.1)]
    w=np.interp(us,[p[0] for p in pts],[p[1] for p in pts]); ker=np.hanning(15); w=np.convolve(np.pad(w,7,'edge'),ker/ker.sum(),'valid')
    # the two sides swell on their own
    a1=1+.35*np.interp(us,np.linspace(-.1,1.2,7),rng.normal(size=7)); a2=1+.35*np.interp(us,np.linspace(-.1,1.2,7),rng.normal(size=7))
    c=np.interp(u,us,vc); wu=np.interp(u,us,w)*np.where(v>c,np.interp(u,us,a1),np.interp(u,us,a2)); lat=np.abs(v-c)
    N1=noise(rng,H,W,26,3); 
    tooth=np.asarray(Image.fromarray(noise(rng,H,W//5+2,4.5,2).astype(np.float32)).resize((W,H),Image.BICUBIC)) # long in x, short in y: teeth along the flow
    d=lat-wu+(N1-.5)*.075+(tooth-.5)*.085*np.clip(wu/.08,0.25,1)
    d=np.maximum(d,-(u+.03)); 
    for i in range(rng.integers(6,10)):
        x=rng.uniform(.2,end); s_=rng.choice([-1,1]); yb=np.interp(x,us,vc)+s_*np.interp(x,us,w)*.9; q=rng.uniform(.03,.085); r=rng.uniform(.007,.014); a=rng.normal()*.5+(.0 if rng.random()<.6 else s_*1.2)+(math.pi if rng.random()<.3 else 0)
        t=np.clip(((u-x)*math.cos(a)+(v-yb)*math.sin(a))/q,0,1); d=np.minimum(d,np.hypot(u-x-q*t*math.cos(a),v-yb-q*t*math.sin(a))-r*(1.5-t))
    for i in range(rng.integers(1,4)): # floor showing through
        x=rng.choice([k1,k2])+rng.normal()*.07; y=np.interp(x,us,vc)+rng.normal()*.05; d=np.maximum(d,-(np.hypot((u-x)/rng.uniform(2,4.5),v-y+.25*(u-x)*rng.normal())-rng.uniform(.005,.010)+(tooth-.5)*.03))
    d=d*PX
    soft=1.3
    if kind=='rag':
        # blades of grass or lumps of soil stay clean
        G=np.zeros((H,W)); 
        for i in range(380):
            x,y=rng.uniform(-64,64),rng.uniform(-40,40); a=rng.normal()*.55+1.57; q=rng.uniform(4,10); tt=np.clip(((X-x)*math.cos(a)+(Y-y)*math.sin(a))/q,-1,1)
            G=np.maximum(G,smooth(1-(np.hypot(X-x-q*tt*math.cos(a),Y-y-q*tt*math.sin(a)))/(rng.uniform(.9,2.0))))
        d=d+(noise(rng,H,W,14,3)-.50)*15
        A=smooth(.5-d/2.4)*(1-.85*G)*(.55+.45*noise(rng,H,W,20,2))
    elif kind=='soft':
        A=smooth(.5-(d+(noise(rng,H,W,10,3)-.5)*7)/11)*(.72+.22*noise(rng,H,W,9,3))
    else: A=smooth(.5-d/soft)
    M=A>.3; full=d<0
    # drop islands that hang on nothing: keep what grows out of the stream
    arr=.60*np.clip(u/end,0,1)+.40*np.clip(lat/np.maximum(wu,.02),0,1.6)/1.3*np.clip(.35+u,0,1)+.07*(N1-.5)
    B=d<3; T=np.ones((H,W)); T[B]=.5*rank(arr,B)[B]+.5*np.clip(arr[B]/max(1e-3,np.quantile(arr[B],.995)),0,1)
    return A,d,T,B,N1,(u,v,c,wu),(us,vc,w,a1,a2,end,k1,k2)
for kind,seed,num in(('pool',900,12),('rag',1000,9),('soft',1100,9)):
    for sheet in range(num//3):
        nm='%s_%d'%(kind,sheet)
        if not want(nm) and not want(kind): continue
        sh=Sheet(nm,1024,1024)
        for q in range(3):
            k=sheet*3+q; rng=np.random.default_rng(seed+k*7); A,d,T,B,N1,_,(us,vc,w,a1,a2,end,k1,k2)=pool(rng,kind,k)
            def cell(i): i+=q*30; return (i%8)*128,(i//8)*80
            for j in range(15):
                t=(j+1)/15; f=np.clip((t*1.08-T)/.08,0,1); a=A*smooth(f) if j<14 else A
                D=edt(a>.5)/S if kind=='pool' else None
                L=.36+.64*np.exp(-np.maximum(D-.4,0)/1.7) if kind=='pool' else .75+.25*(1-a)
                sh.put(*cell(j),a*(.97 if kind=='pool' else .85),L)
            M=A>.3; D=edt(M)/S; N=noise(rng,160,256,22,3); Fd=rank(np.minimum(D,22)**.75*1.0+N*3.2,M); Fd=np.where(M,Fd,0)
            for j in range(1,14): sh.put(*cell(14+j),erode(A*(.97 if kind=='pool' else .85),Fd,j,14,.16),L)
            sh.put(*cell(28),A*(.95 if kind=='pool' else .8),dryluma(D*.8,N))
            g=smooth((noise(rng,160,256,30,2)-.60)/.14)*smooth((D-4.5)/3); sh.put(*cell(29),g*.9,np.ones_like(g))
            if kind=='pool' or True:
                cs=[]
                for x in np.linspace(.04,end-.06,8):
                    r1=np.interp(x,us,w*a1); r2=np.interp(x,us,w*a2); cs.append((x,np.interp(x,us,vc)+(r1-r2)/2,(r1+r2)/2))
                CIRC.append((kind,k,cs,(A>.5).mean()*1.16*.727))
        sh.save()
if CIRC:
    with open(os.path.join(os.path.dirname(os.path.abspath(sys.argv[0])),'circ_%s.txt'%('_'.join(ONLY) or 'all')),'w') as f:
        for kind,k,cs,area in CIRC: f.write('%s %d %.3f %s\n'%(kind,k,area,' '.join('%.3f,%.3f,%.3f'%c for c in cs)))
    print(min(c[3] for c in CIRC),max(c[3] for c in CIRC))
