-- What a frame costs in time and in new objects (bytes that Java has to give out), by section, for a bloody wall: while the runs flow, while it dries, and at rest.
-- The drawing of the game is replaced by nothing here, so that only the mod is counted. Same scene for every version: 15 shots at one wall.
local R=RealisticBlood
setTick(1/60)
local none=function() end
local function quiet() Renderer.renderPoly=none end
seed(21) clear() World.defaultMat="Concrete" for i=85,115 do wallN(i,98) end run(.2) Player.x=100.5 Player.y=102.5
local function draw() fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
for k=1,15 do local gun=k%2==0 local z=newChr("IsoZombie",96.5+(k*37%70)/10,99.1,k) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) Player.x=z.x
  for i=1,(gun and 9 or 1) do fire("OnWeaponHitCharacter",Player,z,weapon("none",gun and 2 or 1,true,gun),1) end z.gone=true for i=1,60 do fire("OnTick") if i%4==0 then draw() end end end
Player.x=100.5 quiet()
local parts={"tick","ground","air"} local events={{"OnTick"},{"RenderOpaqueObjectsInWorld",0,1,1,0},{"OnPostRender"}}
local empty=allocated() empty=allocated()-empty
local function measure(name,frames)
  local b,t,mb,mt={0,0,0},{0,0,0},{0,0,0},{0,0,0} local over=0
  for f=1,frames do local whole=0 for p=1,3 do local e=events[p] local a0,t0=allocated(),nanos() fire(e[1],e[2],e[3],e[4],e[5]) local t1,a1=nanos(),allocated() local by,ms=math.max(0,a1-a0-empty),(t1-t0)/1e6 b[p]=b[p]+by t[p]=t[p]+ms mb[p]=math.max(mb[p],by) mt[p]=math.max(mt[p],ms) whole=whole+ms end if whole>5 then over=over+1 end end
  local s="" for p=1,3 do s=s..string.format(" | %s %.0f KB (most %.0f), %.2f ms (most %.1f)",parts[p],b[p]/frames/1024,mb[p]/1024,t[p]/frames,mt[p]) end
  print(string.format("%-28s all %.0f KB, %.2f ms a frame, over 5 ms: %d of %d%s",name,(b[1]+b[2]+b[3])/frames/1024,(t[1]+t[2]+t[3])/frames,over,frames,s))
end
measure("runs flow, 0 to 10 s",600) measure("10 to 20 s",600) measure("it dries, 20 to 40 s",1200) measure("40 to 60 s",1200)
for i=1,60*500 do fire("OnTick") if i%30==0 then draw() end end
measure("at rest, after 9 minutes",1200) measure("at rest once more",1200)
