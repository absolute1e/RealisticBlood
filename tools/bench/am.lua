local R=RealisticBlood setTick(1/60) local OLD=R.Store==nil local tag=OLD and "old" or "new"
if Q and not OLD then for i=1,1 do end end
local kinds={{"pistol",weapon("none",1,true,false),"ShotHeadFwd",1},{"shotgun",weapon("none",2,true,true),"ShotHeadFwd",7},{"far",weapon("none",2,true,true),"ShotBelly",2},{"bat",weapon("blunt",1.5),"",1},{"axe",weapon("axe",2),"",1}}
for _,k in ipairs(kinds) do local P,M=0,0 for s=1,4 do seed(s*7) clear() World.defaultMat="Ceramic" run(.2) Player.x=k[1]=="far" and 111 or 102.5 Player.y=100.5 local z=newChr("IsoZombie",101,100.5,0) table.insert(Actors,z) z.reaction=k[3] Player.zr="HeadRight"
 for i=1,k[4] do fire("OnWeaponHitCharacter",Player,z,k[2],1) end fire("OnTick") local p=#R.Drops.air() if OLD then p=p+#R.Effects.puffs()+#R.Effects.threads() end P=P+p
 for i=1,75 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end local m=0 if OLD then m=#R.Drops.spots()+#R.Faces.marks() else m=R.Store.count(false) end M=M+m Actors={} snap("shots/am_"..tag.."_"..k[1].."_"..s..".txt") end print(tag,k[1],"particles",P/4,"marks",M/4) end
