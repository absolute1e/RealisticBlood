-- The short runs of test G and the present ones side by side: the same eight shapes, widths and lengths at the same places of a wall. sr_old, sr_new for sr.py.
-- And a wall after ten shotgun shots at one place, 45 s later: ten_old, ten_new.
local R=RealisticBlood
local NEW=(R.Shapes.sheets.tall or R.Shapes.sheets.trail)~=nil
local TAG=NEW and "new" or "old"
local LEN,HALF={12,17,22,27,33,39,46,53,61,70,79,89,100},{0.0225,0.0262,0.03,0.0337}
setTick(1/60)
seed(1) clear() World.defaultMat="Concrete" for i=92,109 do wallN(i,98) end run(.2) Player.x=100.5 Player.y=102.5
for k=0,23 do
  local shape,n=k%8,(k*5+3)%13
  local sx=(97+k*.25-98.02)*64 local x=(math.floor(sx)+.5)/64+98.02 local z=.75
  z=((x+98.02)*32-math.floor((x+98.02)*32-z*192+.5))/192
  local h=HALF[(shape*3+n)%4+1]
  local m={kind="run",look=shape,tile=R.tile(math.floor(x),98,0),axis=2,x=x,y=98.02,z=z,bottom=NEW and z-LEN[n+1]/192 or 0,top=1,wall=true,along=h,across=h,small=false,angle=0,flip=1,
    born=R.now-1,alpha=1,volume=0,len=LEN[n+1]/192,run=false,wait0=0,wait1=0,seed=1}
  R.setTimes(m,false) m.appear=.01 m.dry=9999 R.Store.add(m)
end
for i=1,30 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end
snap("shots/sr_"..TAG..".txt")
seed(33) clear() World.defaultMat="Concrete" for i=92,109 do wallN(i,98) end run(.2) Player.x=100.5 Player.y=102.5
for i=1,10 do local z=newChr("IsoZombie",100.5,99.1,0) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) for k=1,9 do fire("OnWeaponHitCharacter",Player,z,weapon("none",2,true,true),1) end z.gone=true run(1.2) end
for i=1,60*45 do fire("OnTick") if i%6==0 then fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end end
R.Store.each(false,function(m) if not m.axis then R.Store.remove(m) end end) for i=1,20 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end
snap("shots/ten_"..TAG..".txt")
