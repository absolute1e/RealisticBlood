-- What the hiding of flying blood costs: a fight of four zombies among many fences, tables and bushes, with it and without.
local R=RealisticBlood setTick(1/60) local calls=0 local real=Renderer.renderPoly Renderer.renderPoly=function(...) calls=calls+1 return real(...) end
local gun=weapon("Shotgun",2,true,true) local begin=R.Cover.begin
local bare=false local function fight(on,rounds) R.Cover.begin=on and begin or function() begin() end local time,frames,worst,most,sum,ts=0,0,0,0,0,{}
 for r=1,rounds do seed(r) clear() for x=90,110 do for y=90,110 do local k=bare and 1 or (x*7+y*13)%9 if k==0 then thing(x,y,0,{name="fencing_01_57",pic={64,196,60,32},flags={HoppableN=true}}) elseif k==3 then thing(x,y,0,{name="furniture_tables_high_01_16",pic={125,119,1,135},top=30}) elseif k==5 then thing(x,y,0,{name="vegetation_foliage_01_8",pic={126,144,0,94},wind=true}) end end end
  run(.1) local Z={} for i=1,4 do local z=newChr("IsoZombie",98+i*1.3,99+i%2*2,i) z.pose="stands" table.insert(Actors,z) Z[i]=z end
  for f=1,150 do if f%25==1 then fire("OnWeaponHitCharacter",Player,Z[math.floor(f/25)%4+1],gun,1) Player.x=97 Player.y=101 end fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) calls=0 local t=nanos() fire("OnPostRender") t=(nanos()-t)/1e6 ts[#ts+1]=t time=time+t frames=frames+1 sum=sum+calls most=math.max(most,calls) end end
 table.sort(ts) return string.format("mean %.3f ms, 99%% %.3f, most %.3f | calls mean %.1f most %d",time/frames,ts[math.floor(#ts*.99)],ts[#ts],sum/frames,most) end
fight(true,14) fight(false,14) print("with   ",fight(true,16)) print("without",fight(false,16)) print("with   ",fight(true,16)) print("without",fight(false,16))bare=true print("nothing there, with   ",fight(true,16)) print("nothing there, without",fight(false,16))
