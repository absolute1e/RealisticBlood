local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local Chr=getmetatable(Player).__index local bodies=0 local r0=Chr.render Chr.render=function(...) bodies=bodies+1 return r0(...) end
seed(7) clear() setTick(1/30) World.defaultMat="Wood" run(.2) local B={}
for i=1,5 do local z=newChr("IsoZombie",100.3+i*0.12,100.4+(i%2)*0.2,i) table.insert(Actors,z) z.reaction="ShotHeadFwd" Player.x=103 Player.y=100.5 hit(Player,z,weapon("none",1,true,false)) B[i]=die(z,.4) end
local lo,hi=99,0 for i=1,300 do fire("OnTick") bodies=0 fire("RenderOpaqueObjectsInWorld",0,1,1,0) if i>5 then lo=math.min(lo,bodies) hi=math.max(hi,bodies) end end
ok("1 bodies are never redrawn, blood is under them",lo==0 and hi==0,lo,hi) shot("shots/pile.txt")
-- frame of the freeze
seed(8) clear() run(.2) local z=newChr("IsoZombie",100.5,100.5,0) table.insert(Actors,z) z.reaction="ShotHeadFwd" hit(Player,z,weapon("none",1,true,false)) run(1.5) z.dead=true fire("OnZombieDead",z) run(1)
local b=newChr("body",z.x,z.y,z.angle) b.md=z.md z.gone=true table.insert(Actors,b) fire("OnDeadBodySpawn",b) bodies=0 fire("RenderOpaqueObjectsInWorld",0,1,1,0) ok("1 same frame",bodies==0,bodies)
for _,q in ipairs({{0.3,1},{1.6,2},{3,3},{8,4}}) do local t=q[1] run(t-(T0 or 0)) T0=t snap("shots/gr"..q[2]..".txt") end
