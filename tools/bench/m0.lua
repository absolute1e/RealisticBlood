-- the same scenes for the old and the new version. Prints quads per frame (each is a draw call of its own) and Lua time.
local quads=0 Renderer.renderPoly=function() quads=quads+1 end IsoSpriteInstance.new=function() return {render=function() end} end
local Chr=getmetatable(Player).__index local bodies=0 Chr.render=function() bodies=bodies+1 end
setTick(1/60) World.defaultMat="Wood"
local function frame() local a=nanos() fire("OnTick") local b=nanos() fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") local c=nanos() return (b-a)/1e6,(c-b)/1e6 end
local function st(t) table.sort(t) local s=0 for i=1,#t do s=s+t[i] end return string.format("avg %.2f p95 %.2f max %.2f",s/#t,t[math.max(1,math.floor(#t*.95))],t[#t]) end
local PELLETS=7 PELL=7
local function shoot(z) z.reaction="ShotHeadFwd" fire("OnWeaponSwing",Player,W) for i=1,PELLETS do fire("OnWeaponHitCharacter",Player,z,W,1) end end
W=weapon("none",2,true,true) W.getProjectileCount=function() return 9 end
local function corpse(z) z.dead=true fire("OnZombieDead",z) local b=newChr("body",z.x,z.y,z.angle) b.md=z.md z.gone=true table.insert(Actors,b) fire("OnDeadBodySpawn",b) end
-- warm up the interpreter
seed(1) clear() run(.2) for i=1,3 do local z=newChr("IsoZombie",98+i,100.5,i) table.insert(Actors,z) shoot(z) corpse(z) for j=1,60 do frame() end end
-- one shot
seed(2) clear() run(.5) Player.x=100 Player.y=100.5 for y=95,106 do wallW(96,y) end local z=newChr("IsoZombie",98.5,100.5,0) table.insert(Actors,z)
local tk,rd,mq={},{},0 local t0=nanos() shoot(z) local shot=(nanos()-t0)/1e6 for i=1,60 do quads=0 local a,b=frame() tk[i]=a rd[i]=b mq=math.max(mq,quads) end
print("ONE SHOTGUN SHOT: event ms "..string.format("%.2f",shot).." | logic "..st(tk).." | draw "..st(rd).." | most quads "..mq)
-- ten shots, one each half second
seed(3) clear() run(.5) tk,rd,mq={},{},0 for k=0,9 do local z=newChr("IsoZombie",94+(k%5)*1.6,98+math.floor(k/5)*2,k) table.insert(Actors,z) shoot(z) for i=1,10 do quads=0 local a,b=frame() tk[#tk+1]=a rd[#rd+1]=b mq=math.max(mq,quads) end corpse(z) for i=1,20 do quads=0 local a,b=frame() tk[#tk+1]=a rd[#rd+1]=b mq=math.max(mq,quads) end end
print("TEN SHOTS IN 5 S: logic "..st(tk).." | draw "..st(rd).." | most quads "..mq)
-- thirty bodies, calm
seed(4) clear() run(.5) for k=0,29 do local z=newChr("IsoZombie",93+(k%6)*2,94+math.floor(k/6)*2.2,k) table.insert(Actors,z) shoot(z) run(.3) corpse(z) run(.2) end setTick(.2) for i=1,450 do fire("OnTick") if i%5==0 then fire("RenderOpaqueObjectsInWorld",0,1,1,0) end end setTick(1/60) for i=1,60 do frame() end
tk,rd,mq={},{},0 bodies=0 local q=0 for i=1,240 do quads=0 local a,b=frame() tk[i]=a rd[i]=b q=q+quads end print("30 BODIES, CALM, 1.5 min: logic "..st(tk).." | draw "..st(rd).." | quads "..math.floor(q/240).." | bodies redrawn "..math.floor(bodies/240))
if RealisticBlood.Store then print("later, all dry") end setTick(.5) for i=1,1400 do fire("OnTick") if i%20==0 then fire("RenderOpaqueObjectsInWorld",0,1,1,0) end end setTick(1/60) for i=1,60 do frame() end
tk,rd,mq={},{},0 bodies=0 q=0 for i=1,240 do quads=0 local a,b=frame() tk[i]=a rd[i]=b q=q+quads end print("30 BODIES, 12 min later, dry: logic "..st(tk).." | draw "..st(rd).." | quads "..math.floor(q/240))
