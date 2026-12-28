setTick(1/60)
local function scene(tag,s,wall,fn,times)
 seed(s) clear() World.defaultMat="Wood" run(0.3) Player.x=100 Player.y=100.5
 if wall then for y=97,103 do wallW(wall,y) end end
 local z=newChr("IsoZombie",98.6,100.5,0) table.insert(Actors,z) fn(z)
 local t=0 for _,q in ipairs(times) do while t<q-0.001 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) t=t+1/60 end
  snap("shots/"..tag.."_"..math.floor(q*1000)..".txt") end
end
local T={0.05,0.15,0.25,0.4,0.55,0.9}
scene("ph",3,97,function(z) z.reaction="ShotHeadFwd" hit(Player,z,weapon("none",1,true,false)) end,T)
scene("sg",4,97,function(z) z.reaction="ShotBelly" hit(Player,z,weapon("none",2,true,true)) end,T)
scene("kn",5,97,function(z) Player.zr="HeadLeft" hit(Player,z,weapon("long",2)) end,T)
scene("bt",6,97,function(z) Player.zr="HeadRight" hit(Player,z,weapon("blunt",1.2)) end,T)
