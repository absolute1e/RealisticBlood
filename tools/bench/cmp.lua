-- The same scenes for two versions, for a picture side by side: cmp_<scene>_old and cmp_<scene>_new, put together by cmp.py.
local R=RealisticBlood
local TAG=R.Shapes.sheets.trail and "new" or "old"
setTick(1/60)
R.poolSize=function() return 2 end
R.flowAmount=function() return .5 end
local function frame() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
local function fr(s) for i=1,math.floor(s*60+.5) do frame() end end
local shotgun,pistol=weapon("none",2,true,true),weapon("none",1,true,false)
local function shoot(z,w,n) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) for i=1,n do fire("OnWeaponHitCharacter",Player,z,w,1) end end
local function scene(n) snap("shots/cmp_"..n.."_"..TAG..".txt") end
-- clouds
for k,m in ipairs({"Ceramic","Grass","Wood"}) do seed(5) clear() World.defaultMat=m run(.2) Player.x=103 Player.y=100.5 shoot(newChr("IsoZombie",101,100.5,0),shotgun,9) fr(.3) scene("cloud"..k) end
-- strings
seed(4) clear() World.defaultMat="Concrete" run(.2) Player.x=103 Player.y=100.5 shoot(newChr("IsoZombie",101,100.5,0),pistol,1) fr(.17) scene("string1") fr(.13) scene("string2")
seed(9) clear() World.defaultMat="Concrete" run(.2) Player.x=103 Player.y=100.5 shoot(newChr("IsoZombie",101,100.5,0),shotgun,9) fr(.17) scene("string3") fr(.13) scene("string4")
-- a wall: just after the shot, and later
seed(6) clear() World.defaultMat="Concrete" for i=94,107 do wallN(i,98) end run(.2) Player.x=100.5 Player.y=102.5 shoot(newChr("IsoZombie",100.5,99.1,0),shotgun,9) Actors[1].gone=true fr(3) scene("wall1") fr(42) scene("wall2")
-- the same three marks in both versions: over the joint of a wall and a window, on the glass, and a drop with a tail beside it
seed(6) clear() World.defaultMat="Concrete" for i=94,107 do if i==101 then edge("N",i,98,"frame") edge("N",i,98,"glass") else wallN(i,98) end end run(.2) Player.x=100.9 Player.y=102.5
local function face(u,h) local probe=R.Path.newEnd() R.Path.trace(probe,R.tile(math.floor(u),98,0),u,98.5,h+R.Path.FALL*.0069,0,-6,0,nil,true) return probe end
seed(8) R.Faces.splash(face(100.95,.62),.62) seed(3) R.Faces.splash(face(101.52,.5),.45) seed(4) R.Faces.drop(face(100.3,.55),1.2,.03,-1.45) fr(3) scene("window1") fr(42) scene("window2")
-- a puddle at rest, size 2 as the player has it
for k,m in ipairs({"Ceramic","Concrete"}) do seed(5) clear() World.defaultMat=m run(.2) Player.x=100 Player.y=100 R.Pools.start(nil,100.2,100.3,0,{1,1},.1) fr(9) R.Store.each(false,function(q) R.Store.remove(q) end) fr(.5) scene("pool"..k) end
