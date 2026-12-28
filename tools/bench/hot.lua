local R=RealisticBlood setTick(1/60) if LIM then R.Floor.MOST_ON_TILE=LIM end local function fr(n) for i=1,n do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end end local W=weapon("none",2,true,true)
seed(9) clear() World.defaultMat="Wood" run(.2) for k=0,9 do local z=newChr("IsoZombie",100+(k%3)*.5,100+(k%4)*.4,k) table.insert(Actors,z) z.reaction="ShotHeadFwd" Player.x=z.x+2.5 Player.y=z.y+(k%3-1)*.5 for i=1,7 do fire("OnWeaponHitCharacter",Player,z,W,1) end fr(40) die(z,.05) end fr(600) Actors={}
local most=0 for x=92,108 do for y=92,108 do local q=getCell():getGridSquare(x,y,0) if q.fo then most=math.max(most,#q.fo.at) end end end
print("limit",R.Floor.MOST_ON_TILE,"pieces",R.Floor.count,"most on a tile",most) snap("shots/h_"..R.Floor.MOST_ON_TILE..".txt")
