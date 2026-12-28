-- The same shots at a wall for two versions, at several moments: sq_<version>_<inside|outside>_<seconds>, compared pixel by pixel by sq.py. Prints the images each moment takes.
local R=RealisticBlood
local TAG=R.Shapes.sheets.wall_in and "new" or "old"
setTick(1/60)
local count,by=0,{} local real=Renderer.renderPoly Renderer.renderPoly=function(s,t,...) count=count+1 local k=string.match(t.path or '?','RB_(%a+)') or '?' by[k]=(by[k] or 0)+1 return real(s,t,...) end
local function draw() fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
for _,place in ipairs({"outside","inside"}) do
  seed(21) clear() getmetatable(getCell():getGridSquare(100,100,0)).__index.isOutside=function() return place=="outside" end World.defaultMat="Concrete" for i=85,115 do wallN(i,98) end run(.2) Player.x=100.5 Player.y=102.5
  local most,sum,n=0,0,0
  for k=1,15 do local gun=k%2==0 local z=newChr("IsoZombie",96.5+(k*37%70)/10,99.1,k) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) Player.x=z.x
    for i=1,(gun and 9 or 1) do fire("OnWeaponHitCharacter",Player,z,weapon("none",gun and 2 or 1,true,gun),1) end z.gone=true
    for i=1,75 do fire("OnTick") if i%3==0 then count=0 draw() most=math.max(most,count) sum=sum+count n=n+1 end end end
  local s=string.format("%s: fight %.0f, most %d | rest after",place,sum/n,most)
  Player.x=100.5 Player.y=102.5 local t=0
  for _,at in ipairs({5,15,25,45,90,200}) do
    while t<at*60 do t=t+1 fire("OnTick") if t%15==0 then draw() end end
    for i=1,4 do draw() end count=0 by={} draw() if at==25 or at==90 then local q="" for k,v in pairs(by) do q=q.." "..k.." "..v end print(at,q) end s=s..string.format(" %d s: %d,",at,count) snap("shots/sq_"..TAG.."_"..place.."_"..at..".txt")
  end
  print(s)
end
