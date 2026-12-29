-- Blows with a bat between two walls, for two versions: what is drawn at rest and in the fight, what comes to the walls, and the time of the Lua. Many rooms, or chance decides.
local R=RealisticBlood setTick(1/60) local bat=weapon("Blunt",1.4,false) local calls,by,on=0,{},false local real=Renderer.renderPoly
Renderer.renderPoly=function(s,t,...) calls=calls+1 if on then local n=string.match(t.path or "?","RB_(%a+)") or "?" by[n]=(by[n] or 0)+1 end return real(s,t,...) end
local rest,fight,frames,wall,floor,ms,most=0,0,0,0,0,0,0 local N=16
for sd=1,N do seed(sd*13) clear() World.defaultMat="Wood" for i=94,107 do wallN(i,95) wallW(94,i) end run(.3)
  for k=0,5 do seed(sd*50+k) local z=newChr("IsoZombie",95.3+k%3*3,95.4+math.floor(k/3)*2.6,k) z.pose="stands" table.insert(Actors,z) Player.x=z.x+1.1 Player.y=z.y+.7
    for b=1,4 do z.reaction="" fire("OnWeaponHitCharacter",Player,z,bat,1) if b==4 then z.dead=true fire("OnZombieDead",z) z.gone=true end
      for i=1,30 do calls=0 local a=nanos() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") local t=(nanos()-a)/1e6 ms=ms+t fight=fight+calls frames=frames+1 end end end
  for i=1,300 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end calls=0 on=true fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) on=false rest=rest+calls most=math.max(most,calls)
  R.Store.each(false,function(m) if m.axis then wall=wall+1 else floor=floor+1 end end) end
local s="" for k,v in pairs(by) do s=s..string.format(" %s %.1f",k,v/N) end
print(string.format("bat, 6 zombies, 4 blows each: calls in the fight %.1f, at rest %.1f, most %d (%s ) | marks: walls %.1f, floor %.1f | Lua %.2f ms a frame",fight/frames,rest/N,most,s,wall/N,floor/N,ms/frames))