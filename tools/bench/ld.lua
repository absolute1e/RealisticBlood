-- The load of the same fight for two versions: images the mod draws in a frame and time of its Lua. A room with walls, 16 zombies, shotgun, pistol and bat.
local R=RealisticBlood
setTick(1/60)
local quads,drips=0,0
local real=Renderer.renderPoly
Renderer.renderPoly=function(s,t,...) quads=quads+1 if string.find(t.path or "","trail") or string.find(t.path or "","RB_tall") or string.find(t.path or "","RB_run") then drips=drips+1 end return real(s,t,...) end
local function med(t) table.sort(t) local s=0 for i=1,#t do s=s+t[i] end return s/#t,t[math.floor(#t*.95)],t[#t] end
local arms={{weapon("none",2,true,true),9},{weapon("none",1,true,false),1},{weapon("Blunt",1.5,false),1}}
for _,c in ipairs({{"puddles 1",1},{"puddles 2",2}}) do
  R.poolSize=function() return c[2] end
  seed(12) clear() World.defaultMat="Wood"
  for i=94,107 do wallN(i,95) wallW(94,i) end
  run(.3) Player.x=101 Player.y=101
  local q,ms={},{}
  local function frame() quads=0 local a=nanos() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") ms[#ms+1]=(nanos()-a)/1e6 q[#q+1]=quads end
  for k=0,15 do
    local z=newChr("IsoZombie",95.4+k%4*2.6,95.4+math.floor(k/4)*2.4,k) z.pose="stands" z.reaction=k%2==0 and "ShotHeadFwd" or "ShotChest" table.insert(Actors,z)
    Player.x=z.x+1.5 Player.y=z.y+1.5
    local w=arms[k%3+1]
    for i=1,w[2] do fire("OnWeaponHitCharacter",Player,z,w[1],1) end
    z.dead=true z.floor=true fire("OnZombieDead",z)
    for i=1,50 do frame() end
    local b=newChr("body",z.x,z.y,z.angle) b.md=z.md z.gone=true table.insert(Actors,b) fire("OnDeadBodySpawn",b)
    for i=1,40 do frame() end
  end
  local frames=#q local a,b,d=med(q) local e,f,g=med(ms)
  print(string.format("%s, the fight : images %.0f on average, 95%% below %d, most %d | Lua %.2f ms, 95%% below %.2f | runs %.1f",c[1],a,b,d,e,f,drips/frames)) drips=0
  for i=1,1500 do fire("OnTick") if i%5==0 then fire("RenderOpaqueObjectsInWorld",0,1,1,0) end end
  q,ms={},{} for i=1,120 do frame() end
  a,b,d=med(q) e,f=med(ms) print(string.format("%s, 25 s later: images %.0f, most %d | Lua %.2f ms",c[1],a,d,e))
end
