local R=RealisticBlood setTick(1/60) local W=weapon("none",2,true,true) local Pi=weapon("none",1,true,false) local function fr(n) for i=1,n do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end end
-- same shot on grass and on the road
for _,m in ipairs({"Concrete","Grass"}) do seed(7) clear() World.defaultMat=m run(.2) Player.x=102 Player.y=100.5 local z=newChr("IsoZombie",100,100.5,0) z.lean=.4 table.insert(Actors,z) z.reaction="ShotHeadFwd" for i=1,7 do fire("OnWeaponHitCharacter",Player,z,W,1) end fr(14) snap("shots/g_"..m..".txt") end
-- a street with many dead
seed(11) clear() World.defaultMat="Concrete" run(.2) for k=0,11 do local z=newChr("IsoZombie",96+(k%4)*2.6,96+math.floor(k/4)*3,k*1.7) table.insert(Actors,z) z.reaction="ShotHeadFwd" Player.x=z.x+2.5 Player.y=z.y+(k%3-1) local w=k%3==2 and Pi or W for i=1,(w==W and 7 or 1) do fire("OnWeaponHitCharacter",Player,z,w,1) end fr(45) die(z,.05) end
Player.x=100 Player.y=99 fr(700) Draws=0 fr(1) print("street draws",Draws,"pieces",R.Floor.count) snap("shots/street.txt")
-- a room: walls on two sides
seed(12) clear() World.defaultMat="Wood" run(.2) for i=96,104 do wallW(97,i) wallN(i+1,97) end Player.x=101.5 Player.y=100.5 for k=0,2 do local z=newChr("IsoZombie",98.6+k*.9,99.2+k*.5,3) table.insert(Actors,z) z.reaction="ShotHeadFwd" for i=1,7 do fire("OnWeaponHitCharacter",Player,z,W,1) end fr(60) die(z,.05) end fr(700) Draws=0 fr(1) print("room draws",Draws) snap("shots/room.txt")
