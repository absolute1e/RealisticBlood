-- what is drawn at rest, by picture, several seeds
local R=RealisticBlood
setTick(1/60)
local by,on={},false
local real=Renderer.renderPoly
Renderer.renderPoly=function(s,t,...) if on and (string.find(t.path or "","RB_run") or string.find(t.path or "","RB_trail") or string.find(t.path or "","RB_tall")) then RunsDrawn=(RunsDrawn or 0)+1 end if on then local n=string.match(t.path or "?","RB_(%a+)") or "?" by[n]=(by[n] or 0)+1 end return real(s,t,...) end
local arms={{weapon("none",2,true,true),9},{weapon("none",1,true,false),1},{weapon("Blunt",1.5,false),1}}
local cuts,spots,marks,fight,frames,most=0,0,0,0,0,0
for sd=1,10 do
  seed(sd*7) clear() World.defaultMat="Wood" for i=94,107 do wallN(i,95) wallW(94,i) end run(.3) Player.x=101 Player.y=101
  local q=0 local r2=Renderer.renderPoly
  for k=0,15 do
    local z=newChr("IsoZombie",95.4+k%4*2.6,95.4+math.floor(k/4)*2.4,k) z.pose="stands" z.reaction=k%2==0 and "ShotHeadFwd" or "ShotChest" table.insert(Actors,z) Player.x=z.x+1.5 Player.y=z.y+1.5
    local w=arms[k%3+1] for i=1,w[2] do fire("OnWeaponHitCharacter",Player,z,w[1],1) end z.gone=true
    for i=1,90 do fire("OnTick") if i%3==0 then on=true by.sum=0 local a=0 for n,v in pairs(by) do a=a+v end fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") on=false local b=0 for n,v in pairs(by) do b=b+v end fight=fight+b-a frames=frames+1 most=math.max(most,b-a) end end
  end
  by={} for i=1,1500 do fire("OnTick") if i%30==0 then fire("RenderOpaqueObjectsInWorld",0,1,1,0) end end
  on=true fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") on=false
  R.Store.each(false,function(m) if m.axis then marks=marks+1 if m.kind=="spot" then spots=spots+1 if m.cuts then cuts=cuts+1 end end end end)
  for n,v in pairs(by) do Tot=Tot or {} Tot[n]=(Tot[n] or 0)+v end by={}
end
local s,all="",0 for n,v in pairs(Tot) do s=s..string.format(" %s %.0f",n,v/10) all=all+v/10 end
print(string.format("fight %.0f most %d | rest %.0f:%s | runs in the fight %.1f | marks on walls %.0f, drops %.0f, cut %.0f",fight/frames,most,all,s,RunsDrawn/frames,marks/10,spots/10,cuts/10))
