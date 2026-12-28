-- How many images a mark on a wall takes, by kind: pieces of its picture, and images drawn 25 s after the shot. A wall like that of test H: 8 shots of the shotgun and 7 of the pistol.
local R=RealisticBlood
setTick(1/60)
local by,on={},false
local real=Renderer.renderPoly
Renderer.renderPoly=function(s,t,...) if on then local n=string.match(t.path or "?","RB_(%a+)") or "?" by[n]=(by[n] or 0)+1 end return real(s,t,...) end
local function draw() fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
local sum,rest,fight,frames,most,marks={}, 0,0,0,0,0
local pieces,n={}, {}
for sd=1,5 do
  seed(sd*11) clear() World.defaultMat="Wood" for i=80,120 do wallN(i,95) end run(.3) Player.x=100 Player.y=99
  for k=1,15 do local gun=k%2==0 local z=newChr("IsoZombie",96.5+(k*37%70)/10,96.1+k%3*.3,k) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) Player.x=z.x Player.y=z.y+1.6
    for i=1,(gun and 9 or 1) do fire("OnWeaponHitCharacter",Player,z,weapon("none",gun and 2 or 1,true,gun),1) end z.gone=true
    for i=1,75 do fire("OnTick") if i%3==0 then by={} on=true draw() on=false local c=0 for _,v in pairs(by) do c=c+v end fight=fight+c frames=frames+1 most=math.max(most,c) end end end
  for i=1,1500 do fire("OnTick") if i%30==0 then draw() end end
  by={} on=true draw() on=false for k,v in pairs(by) do sum[k]=(sum[k] or 0)+v/5 rest=rest+v/5 end
  R.Store.each(false,function(m) if m.axis then marks=marks+.2 n[m.kind]=(n[m.kind] or 0)+.2 if m.pieces then pieces[m.kind]=(pieces[m.kind] or 0)+#m.pieces/5 end end end)
end
local s="" for k,v in pairs(sum) do s=s..string.format(" %s %.0f",k,v) end
print(string.format("fight %.0f, most %d | rest %.0f:%s",fight/frames,most,rest,s)) s="" for k,v in pairs(n) do s=s..string.format(" %s %.0f marks, %.1f pieces each;",k,v,(pieces[k] or 0)/v) end print(s)
