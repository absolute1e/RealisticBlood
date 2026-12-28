-- Film of one hit for each weapon: pictures fl_<weapon>_<frame>, put together by fl.py
local R=RealisticBlood setTick(1/60) local list={{"bat",weapon("Blunt",1.5,false),1,5},{"pistol",weapon("none",1,true,false),1,4},{"shotgun",weapon("none",2,true,true),9,3}}
for _,w in ipairs(list) do seed(w[4]) clear() World.defaultMat="Concrete" run(.2) Player.x=103 Player.y=100.5 local z=newChr("IsoZombie",101,100.5,0) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) for i=1,w[3] do fire("OnWeaponHitCharacter",Player,z,w[2],1) end
 local k=0 for f=1,40 do fire("OnTick") if f==3 or f==6 or f==10 or f==14 or f==18 or f==22 or f==27 or f==33 then k=k+1 snap("shots/fl_"..w[1].."_"..k..".txt") end end end
