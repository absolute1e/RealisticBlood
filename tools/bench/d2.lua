local pr,n=print,0 print=function(...) n=n+1 end local fake=0 getTimestampMs=function() return math.floor(fake) end
seed(3) clear() setTick(1/60) W=weapon("none",2,true,true) local z=newChr("IsoZombie",98,100.5,1) table.insert(Actors,z) z.reaction="ShotHeadFwd" for i=1,7 do fire("OnWeaponHitCharacter",Player,z,W,1) end
for i=1,1200 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") if i%2==0 then fire("OnPostUIDraw") end fake=fake+16.7 end print=pr print((n==0 and not RealisticBlood.Meter.on) and "ok   silent when off" or "FAIL prints when off",n)
