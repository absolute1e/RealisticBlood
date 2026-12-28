-- A short run and a long one with the same look and width side by side, for lk.py: they must have the same thickness and colour. And how wide both kinds are in real shots.
local R=RealisticBlood
setTick(1/60)
seed(1) clear() World.defaultMat="Concrete" for i=92,109 do wallN(i,98) end run(.2) Player.x=100.5 Player.y=102.5
for k=0,15 do local shape=math.floor(k/2) local long=k%2==1 local x=97.5+k*.3 local len=long and .8 or .4
  local m={kind=long and "trail" or "run",look=shape,tile=R.tile(math.floor(x),98,0),axis=2,x=x,y=98.02,z=.8,bottom=long and 0 or .4,top=1,wall=true,along=.028,across=long and .03 or 0,small=false,angle=0,flip=1,
    born=R.now-1,alpha=1,volume=0,len=len,run=false,wait0=0,wait1=0,seed=1}
  R.setTimes(m,false) m.appear=.01 m.dry=9999 R.Store.add(m) end
for i=1,30 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end snap("shots/lk.txt")
local n,s,least,most={run=0,trail=0},{run=0,trail=0},{run=9,trail=9},{run=0,trail=0}
for sd=1,60 do seed(sd) clear() World.defaultMat="Concrete" for i=94,107 do wallN(i,98) end run(.2) Player.x=100.5 Player.y=102.5
  for i=0,3 do local p=R.Path.newEnd() R.Path.trace(p,R.tile(96+i*3,98,0),96.5+i*3,98.5,.5,0,-6,0,nil,true) R.Faces.splash(p,.65) end for i=1,70 do fire("OnTick") end
  R.Store.each(false,function(m) local k=m.kind if n[k] then n[k]=n[k]+1 s[k]=s[k]+m.along least[k]=math.min(least[k],m.along) most[k]=math.max(most[k],m.along) end end) end
for _,k in ipairs({"run","trail"}) do print(k,n[k],string.format("half width %.4f, %.4f to %.4f",s[k]/n[k],least[k],most[k])) end
