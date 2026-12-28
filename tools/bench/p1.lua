setTick(1/30)
seed(21) clear() World.defaultMat="Wood" run(0.2) Player.x=106 Player.y=106
for i=0,11 do local z=newChr("IsoZombie",96+(i%4)*2.6,96+math.floor(i/4)*2.6,i*0.9) table.insert(Actors,z) z.reaction="ShotHeadFwd" Player.x=z.x+3 Player.y=z.y hit(Player,z,weapon("none",1,true,false)) die(z,0.8) end
local t=0
Actors={}
for _,q in ipairs({1,2.5,4,8}) do run(q-t) t=q shot("shots/pl_"..math.floor(q*10)..".txt") end
print("pools",#RB.Pools.list()) for _,p in ipairs(RB.Pools.list()) do io_=io_ or "" io_=io_.." "..p.kind..p.shape..string.format("/%.2f",p.area) end print(io_)
setTick(0.5) for _,q in ipairs({120,300,450,720}) do run(q-t) t=q shot("shots/pl_"..math.floor(q*10)..".txt") end
