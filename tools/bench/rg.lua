-- A rug: blood that comes down on it, and a puddle, hang on the rug and not on the boards under it; when the rug is taken away they lie on the boards. An object of a mod that fails leaves the colours free.
local R=RealisticBlood setTick(1/60) local tag=string.match(R.VERSION,"test (%u)") or "N"
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local function fr(n) for i=1,n do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end end
local function lay() local n=0 for y=99,101 do for x=99,100 do World.rugs[x..","..y..",0"]="floors_rugs_01_"..({"22","17","18","19","20","21"})[(y-99)*2+x-98] end end end
local function hung() local rug,under,beside=0,0,0 for x=94,106 do for y=94,106 do local q=getCell():getGridSquare(x,y,0) local on=World.rugs[x..","..y..",0"] if on then rug=rug+(q.ro and #q.ro.at or 0) under=under+(q.fo and #q.fo.at or 0) else beside=beside+(q.fo and #q.fo.at or 0) end end end return rug,under,beside end
seed(5) clear() World.defaultMat="Wood" lay() run(.3)
local z=newChr("IsoZombie",99.6,100.3,1) z.pose="stands" table.insert(Actors,z) Player.x=98.2 Player.y=100.9 local gun=weapon("Shotgun",2,true,true)
fire("OnWeaponHitCharacter",Player,z,gun,1) fr(8) snap("shots/rg_"..tag.."_air.txt") fr(120)
local a,b,c=hung() ok("marks hang on the rug, not under it",a>10 and b==0 and c>5,"on it",a,"under it",b,"beside it",c)
local mat=R.tile(99,100,0).mat==R.MATERIALS.Carpet ok("it is a carpet for the mod",mat and R.tile(102,100,0).mat==R.MATERIALS.Wood)
fire("OnWeaponHitCharacter",Player,z,gun,1) die(z,.3) fr(60*140) local a2,b2=hung() ok("the puddle too",a2>a and b2==0 and #ALL("p")==1,"on it",a2,"under it",b2) snap("shots/rg_"..tag.."_pool.txt")
World.rugs={} for x=99,100 do for y=99,101 do getCell():getGridSquare(x,y,0).ro=nil end end fr(60*60) local _,_,all=hung() ok("the rug was taken away: the blood lies on the boards",all>c+10,"on the boards",all)
if R.Cover then
 -- an object whose methods fail
 clear() run(.2) thing(100,100,0,{name="mod_thing_0",pic={100,200,10,20}}) local q=getCell():getGridSquare(100,100,0) local objects=q.getObjects q.getObjects=function(s) local l=objects(s) local o=l:get(l:size()-1) if o and o.getSprite and o:getSprite() then o.getAlpha=function() error("a mod") end end return l end
 local z2=newChr("IsoZombie",98.95,100.15,2.3) z2.pose="stands" table.insert(Actors,z2) Player.x=97.8 Player.y=101.3 fire("OnWeaponHitCharacter",Player,z2,gun,1) fr(12) ok("a broken object leaves the colours free",Locked==false)
end