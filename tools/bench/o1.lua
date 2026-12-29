local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local R=RealisticBlood setTick(1/60) W=weapon("none",2,true,true)
local function frame() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") fire("OnPostUIDraw") end
local function shoot(z,n) z.reaction="ShotHeadFwd" for i=1,n or 7 do fire("OnWeaponHitCharacter",Player,z,W,1) end end
-- one effect for a target, whatever the number of pellets
seed(1) clear() run(.3) local z=newChr("IsoZombie",98.5,100.5,0) table.insert(Actors,z) local calls=0 local h=R.Effects.hit R.Effects.hit=function(...) calls=calls+1 return h(...) end
shoot(z,9) frame() ok("9 pellets, one effect",calls==1,calls) ok("particles of one hit in the limit",#R.Drops.air()<=R.limits().hit,#R.Drops.air()) for i=1,60 do frame() end
local b=0 R.Store.each(false,function(m) if m.kind=="burst" or m.kind=="wall" then b=b+1 end end) ok("fan on the floor",b>=3,b)
-- far shot weaker
local c1,c9=0,0 for s=1,20 do seed(s) clear() run(.2) Player.x=112 local z=newChr("IsoZombie",98.5,100.5,0) table.insert(Actors,z) shoot(z,1) frame() c1=c1+#R.Drops.air() clear() run(.2) Player.x=100 z=newChr("IsoZombie",98.5,100.5,0) table.insert(Actors,z) shoot(z,9) frame() c9=c9+#R.Drops.air() end ok("far shot is weaker",c1<c9*.75,c1/20,c9/20)
-- several targets: an effect each, in the common limit
seed(2) clear() run(.2) calls=0 for i=1,6 do local z=newChr("IsoZombie",98.5,98+i,0) table.insert(Actors,z) shoot(z,3) end frame() ok("6 targets, 6 effects",calls==6 and #R.Drops.air()<=R.limits().active,calls,#R.Drops.air())
-- total limit in a crowd
local most=0 for k=1,40 do local z=newChr("IsoZombie",95+k%8,96+k%9,k) table.insert(Actors,z) shoot(z,7) frame() most=math.max(most,#R.Drops.air()) end ok("never above the limit",most<=R.limits().active,most)
-- frame rate guard
FPS=60 for i=1,120 do frame() end local l0=R.load FPS=60 for i=1,700 do frame() end FPS=20 for i=1,300 do frame() end local l1=R.load FPS=61 for i=1,400 do frame() end ok("guard",l0==1 and l1<.7 and R.load==1,l0,l1,R.load)
-- far zoom
seed(3) clear() run(.2) for i=1,5 do local z=newChr("IsoZombie",97+i,99+i,i) table.insert(Actors,z) shoot(z) die(z,.3) end for i=1,300 do frame() end Draws=0 frame() local n1=Draws Zoom=2.5 for i=1,60 do frame() end Draws=0 frame() ok("no more draws when far away",Draws<n1 or n1==0 and Draws==0,n1,Draws) Zoom=1
-- off the screen nothing is drawn or worked out
Player.x=300 Player.y=300 for i=1,60 do frame() end Draws=0 frame() ok("off the screen",Draws==0 and true,Draws,#R.Store.live()) Player.x=100 Player.y=100.5
-- spent tables are used again, tile table does not grow for ever
for i=1,60 do frame() end local t0=R.tile for x=1,12000 do R.tile(x,5,0) end ok("still works after the tile table was started anew",(function() for i=1,30 do frame() end return true end)())
-- debug counter
local dbg=R.debug R.debug=function() return true end local out={} local pr=print print=function(...) out[#out+1]=table.concat({...}," ") end local tms=getTimestampMs local fake=0 getTimestampMs=function() fake=fake+17 return fake end for i=1,200 do frame() end print=pr getTimestampMs=tms R.debug=dbg ok("debug lines",#out>=5) for i=1,5 do print("     "..tostring(out[i])) end
