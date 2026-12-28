-- The first shot of a game frame by frame: tick, ground, air. With N rehearsed frames before it (0 none).
local R=RealisticBlood setTick(1/60)
function getTimestampMs() return math.floor(nanos()/1e6) end
local function others(seconds) local ends=nanos()+seconds*1e9 local list,sum={},0 while nanos()<ends do for i=1,2000 do local k=i%50 list[k]={x=i,y=i*2,n="a"..k} local o=list[(k*7)%50] or list[k] sum=sum%1000+math.sin(i)+o.x if o.n=="a7" then sum=math.floor(sum) end end end end
others(4) World.rehearse=true if R.Render.rehearsals then R.Render.rehearsals=REHEARSED or 320 end
seed(3) clear() World.defaultMat="Wood" for i=80,400 do wallN(i,95) end run(.5) Player.x=100 Player.y=102
local a=nanos() local n=0 for i=1,700 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") if i%100==0 then io=nil print(string.format("  idle frames to %d: %.2f ms each",i,(nanos()-a)/1e8)) a=nanos() end end
local hc,pc,ac,pn=0,0,0,0 local hf=R.Render.hits R.Render.hits=function() local a=nanos() hf() hc=hc+nanos()-a end local rp=Renderer.renderPoly Renderer.renderPoly=function(...) local a=nanos() local r=rp(...) pc=pc+nanos()-a pn=pn+1 return r end
for shot=1,3 do hc,pc,pn=0,0,0 local z=newChr("IsoZombie",100+shot,97,0) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) local W=weapon("none",2,true,true)
 local s,top,air,tick="",0,0,0 for f=1,60 do local t0=nanos() if f==1 then for i=1,9 do fire("OnWeaponHitCharacter",Player,z,W,1) end end local t1=nanos() fire("OnTick") local t2=nanos() fire("RenderOpaqueObjectsInWorld",0,1,1,0) local t3=nanos() fire("OnPostRender") local t4=nanos()
  air=air+(t4-t3)/1e6 tick=tick+(t2-t1)/1e6 top=math.max(top,(t4-t1)/1e6) if f<=14 or f%10==0 then s=s..string.format(" %d:%.1f/%.1f/%.1f",f,(t2-t1)/1e6,(t3-t2)/1e6,(t4-t3)/1e6) end end
 z.gone=true print(string.format("   debug circles %.0f ms, the mock of renderPoly %.0f ms for %d calls",hc/1e6,pc/1e6,pn)) print(string.format("shot %d: worst %.1f, all ticks %.0f, all air %.0f |%s",shot,top,tick,air,s)) for i=1,60 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end end
