if OLDV then require "RealisticBlood/RB_ZMeter" end
local R=RealisticBlood local fake=0 getTimestampMs=function() return floor(fake) end floor=math.floor
if R.debug then R.debug=function() return true end end
local real,rb=0,0 local rp=Renderer.renderPoly Renderer.renderPoly=function() real=real+1 fake=fake+0.004 end IsoSpriteInstance.new=function() return {render=function() end} end
local Chr=getmetatable(Player).__index Chr.render=function() rb=rb+1 end
setTick(1/240) local out={} local pr=print print=function(...) out[#out+1]=table.concat({...}," ") end
seed(3) clear() run(.3) W=weapon("none",2,true,true) local fr=0
local function frame() local t=fake fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") fr=fr+1 if fr%4==0 then fire("OnPostUIDraw") end fake=math.max(fake,t+1000/240) end
for k=1,6 do local z=newChr("IsoZombie",97+k,100.5,k) table.insert(Actors,z) z.reaction="ShotHeadFwd" for i=1,7 do fire("OnWeaponHitCharacter",Player,z,W,1) end for i=1,40 do frame() end die(z,.05) for i=1,120 do frame() end end
for i=1,3 do table.insert(Actors,newChr("IsoZombie",104+i,103,0)) end
for i=1,1500 do frame() end
-- one more report with everything at rest, and the truth beside it
local n0=#out real,rb,fr=0,0,0 local t0=fake for i=1,2400 do frame() end print=pr
for i=1,#out do if string.find(out[i],"HIT",1,true) then print(out[i]) break end end
for i=#out-4,#out do print(out[i]) end print("TRUTH per frame: draw calls",real/fr,"bodies",rb/fr,"fps",fr*1000/(fake-t0),"drawing ms",real*.004/fr)
