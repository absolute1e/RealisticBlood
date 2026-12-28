-- Four splashes in a row on a wall for two versions, 45 s later: cw_old, cw_new, for cw.py
local R=RealisticBlood
local TAG=(R.Shapes.sheets.tall or R.Shapes.sheets.trail) and "new" or "old"
setTick(1/60)
seed(21) clear() World.defaultMat="Concrete" for i=92,109 do wallN(i,98) end run(.2) Player.x=100.5 Player.y=102.5
for i=0,3 do local z=newChr("IsoZombie",97.2+i*1.9,99.1,0) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) Player.x=z.x for k=1,9 do fire("OnWeaponHitCharacter",Player,z,weapon("none",2,true,true),1) end z.gone=true run(1.5) end
for i=1,60*45 do fire("OnTick") if i%6==0 then fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end end
R.Store.each(false,function(m) if not m.axis then R.Store.remove(m) end end) for i=1,20 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end
snap("shots/cw_"..TAG..".txt")
