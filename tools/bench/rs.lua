-- Images at rest, mean of ten walls with 15 shots each, after 25, 200 and 600 seconds, by kind.
local R=RealisticBlood setTick(1/20)
local count,by=0,{} local real=Renderer.renderPoly Renderer.renderPoly=function(s,t,...) count=count+1 local k=string.match(t.path or "?","RB_(%a+)") or "?" by[k]=(by[k] or 0)+1 return real(s,t,...) end
local function draw() fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
local sum,kinds,fight,n={}, {}, 0,0 local T={25,200,600}
for sd=1,10 do seed(sd*17) clear() World.defaultMat="Concrete" for i=85,115 do wallN(i,98) end run(.2) Player.x=100.5 Player.y=102.5
  for k=1,15 do local gun=k%2==0 local z=newChr("IsoZombie",96.5+(k*37%70)/10,99.1,k) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) Player.x=z.x for i=1,(gun and 9 or 1) do fire("OnWeaponHitCharacter",Player,z,weapon("none",gun and 2 or 1,true,gun),1) end z.gone=true for i=1,25 do fire("OnTick") count=0 draw() fight=fight+count n=n+1 end end
  Player.x=100.5 local t=0 for q,at in ipairs(T) do while t<at*20 do t=t+1 fire("OnTick") if t%20==0 then draw() end end for i=1,4 do draw() end count,by=0,{} draw() sum[q]=(sum[q] or 0)+count/10 kinds[q]=kinds[q] or {} for k,v in pairs(by) do kinds[q][k]=(kinds[q][k] or 0)+v/10 end end end
print(string.format("fight %.0f",fight/n)) for q,at in ipairs(T) do local s="" for k,v in pairs(kinds[q]) do s=s..string.format(" %s %.0f",k,v) end print(string.format("after %d s: %.0f |%s",at,sum[q],s)) end
