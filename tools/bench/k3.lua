Renderer.renderPoly=function() end IsoSpriteInstance.new=function() return {render=function() end} end
clear() Player=newChr("IsoPlayer",100,100.5,0) seed(5) setTick(1/60) for y=92,110 do wallW(95,y) end
local function st(n,t) table.sort(t) local s=0 for i=1,#t do s=s+t[i] end print(string.format("%s avg %.2f median %.2f p95 %.2f max %.2f",n,s/#t,t[math.floor(#t/2)],t[math.floor(#t*0.95)],t[#t])) end
local rb,tk={},{}
local function go(n,rec) for i=1,n do local a=nanos() fire("OnTick") local b=nanos() fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") local c=nanos() if rec then rb[#rb+1]=(c-b)/1e6 tk[#tk+1]=(b-a)/1e6 end end end
local function kill(i) local q=newChr("IsoZombie",96.5+(i%5)*1.5,97+math.floor(i/5)*2,i) table.insert(Actors,q) q.reaction="ShotHeadFwd" hit(Player,q,weapon("none",2,true,true)) go(20,i>5) q.dead=true fire("OnZombieDead",q) local b=newChr("body",q.x,q.y,q.angle) b.md=q.md q.gone=true table.insert(Actors,b) fire("OnDeadBodySpawn",b) end
for i=1,6 do kill(i) end rb,tk={},{} for i=6,15 do kill(i) end go(120,true) st("10 kills in 5 s: render",rb) st("tick",tk) local dr=0 Renderer.renderPoly=function() dr=dr+1 end go(1) Renderer.renderPoly=function() end print("draws",dr,"spots",#RB.Drops.spots(),"faces",#RB.Faces.marks(),"pools",#RB.Pools.list())
rb,tk={},{} go(400,true) st("calm render",rb) st("tick",tk)
