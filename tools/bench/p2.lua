setTick(1/30)
for _,m in ipairs({"Grass","Carpet","Dirt","Concrete","Ceramic"}) do
seed(8) clear() World.defaultMat=m run(0.2)
for i=0,3 do local z=newChr("IsoZombie",98+(i%2)*2,98+math.floor(i/2)*2,i*1.3) table.insert(Actors,z) z.reaction="ShotHeadFwd" Player.x=z.x+3 Player.y=z.y hit(Player,z,weapon("none",1,true,false)) die(z,0.8) end Actors={}
run(12) shot("shots/mt_"..m..".txt") end
