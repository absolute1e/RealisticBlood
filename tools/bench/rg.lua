-- Rugs. A rug is a little higher than the floor, so what hangs on the floor under it cannot be seen (test N: with the depth of the floor also what hung on the rug). Drops, bursts, puddles lie on it, go on beside it
-- without a gap, go with it, are there again after loading; also upstairs and on a door mat. Pictures shots/rg_<version>_<what>.txt for rg.py.
local R=RealisticBlood setTick(1/60) local tag=string.match(R.VERSION,"test (%u)") or "P" local new=R.Floor.watch~=nil
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local function fr(n) for i=1,n do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end end
local BIG={"22","23","18","19","16","17"}
local function lay(z) for y=99,101 do for x=99,100 do World.rugs[x..","..y..","..(z or 0)]="floors_rugs_01_"..BIG[(y-99)*2+x-98] end end end
local function hung(z) local rug,under,beside=0,0,0 for x=94,106 do for y=94,106 do local q=getCell():getGridSquare(x,y,z or 0) local on=World.rugs[x..","..y..","..(z or 0)] if on then for _,i in ipairs(q.ro and q.ro.at or {}) do if i.cling or not new then rug=rug+1 end end under=under+(q.fo and #q.fo.at or 0) else beside=beside+(q.fo and #q.fo.at or 0) end end end return rug,under,beside end
local gun=weapon("none",2,true,true) gun.both=true
local function kill(sd,x,y,z,noRug,mat) seed(sd) clear() if z==1 then World.upper=true end World.defaultMat="Wood" if not noRug then if mat then World.rugs["100,100,0"]=mat else lay(z) end end run(.3) local q=newChr("IsoZombie",x or 99.6,y or 100.3,1) q.z=z or 0 q.pose="stands" table.insert(Actors,q) Player.z=z or 0 Player.x=q.x-1.4 Player.y=q.y+.6 q.reaction="ShotHeadFwd" for i=1,2 do fire("OnWeaponHitCharacter",Player,q,gun,1) fr(70) end q.angle=2.6 local b=die(q,.3) fr(60*9) Player.z=0 return b end
local function clearSave() for q in pairs(ModData.getOrCreate("RealisticBlood")) do ModData.getOrCreate("RealisticBlood")[q]=nil end end
kill(5) snap("shots/rg_"..tag.."_rug.txt") local a,b,c=hung() ok("blood hangs on the rug and beside it",a>20 and c>10,"on it",a,"beside it",c) ok("a puddle",#ALL("p")==1) kill(5,nil,nil,nil,true) snap("shots/rg_"..tag.."_bare.txt")
kill(5,100.4,100.6,0,false,"floors_rugs_01_56") snap("shots/rg_"..tag.."_mat.txt") a=hung() ok("on a door mat",a>5,a) kill(6,nil,nil,1) a=hung(1) ok("on a rug upstairs",a>20,a) World.upper=nil
if new then
 local function reload() fire("OnSave") for k in pairs(World.rugs) do local x,y,z=string.match(k,'^(%d+),(%d+),(%d+)') getCell():getGridSquare(tonumber(x),tonumber(y),tonumber(z)).ro=nil end for x=94,106 do for y=94,106 do getCell():getGridSquare(x,y,0).fo=nil end end fire("OnMainMenuEnter") fire("OnGameStart") fr(300) end
 kill(5) local a0,u0,b0=hung() local m0=R.Store.count(false) snap("shots/rg_"..tag.."_before.txt") reload() a,b,c=hung() ok("after loading it is there again",R.Store.count(false)==m0 and a>a0*.7,m0,R.Store.count(false),"pictures",a0,a) snap("shots/rg_"..tag.."_loaded.txt")
 -- one tile of it is taken away, as the player does it piece by piece
 local q=getCell():getGridSquare(100,100,0) World.rugs["100,100,0"]=nil q.ro=nil fr(30) ok("taken away: nothing is left on that tile, the rest stays",#q.fo.at==0 and hung()>0,#q.fo.at,hung()) reload() q=getCell():getGridSquare(100,100,0) ok("nor after loading",#(q.fo and q.fo.at or {})==0,#(q.fo and q.fo.at or {}))
 World.rugs={} for x=99,100 do for y=99,101 do getCell():getGridSquare(x,y,0).ro=nil end end fr(60) local n=0 for x=99,100 do for y=99,101 do local s=getCell():getGridSquare(x,y,0) n=n+(s.fo and #s.fo.at or 0) end end ok("the whole rug: the floor under it is clean, that beside it is not",n==0 and select(3,hung())>5,n,select(3,hung())) clearSave()
 for k,c in ipairs({{"floors_rugs_01_56",99.75,100.3,1,.1},{"floors_rugs_01_16",100.6,100.75,.7,.7}}) do for way=1,2 do seed(8800+k) for i=1,5 do R.rnd(0,1) end clear() World.defaultMat="Wood" if way==1 then World.rugs["100,100,0"]=c[1] end run(.2) Player.x=104 Player.y=104 local ch=ZombRand
  local dir=R.Floor.direction R.Floor.direction=function(kind,dx,dy) return dir(kind,kind=="pool" and c[4] or dx,kind=="pool" and c[5] or dy) end seed(5) local p=R.Pools.start(nil,c[2],c[3],0,{.95,.95},.1) p.grow=5 R.Floor.direction=dir R.Store.each(false,function(m) R.Store.remove(m) end) local from=p.born
  for i,at in ipairs({1,2.4,4,5.6}) do while R.now<from+at do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) R.Store.each(false,function(m) R.Store.remove(m) end) end snap("shots/rs_"..k..way.."_"..i..".txt") end end end
 -- a rug over old blood hides it, and it does not come up through it after loading
 kill(5,nil,nil,nil,true) lay() fr(60) a=hung() reload() local a2=hung() ok("a rug laid over old blood hides it, also after loading",a==0 and a2==0,a,a2) clearSave()
 -- trash has the property of a rug
 clear() World.defaultMat="Wood" World.rugs["100,100,0"]="trash_01_3" run(.2) ok("trash is no rug",R.tile(100,100,0).mat==R.MATERIALS.Wood)
 -- an object whose methods fail leaves the colours free
 clear() run(.2) thing(100,100,0,{name="mod_thing_0",pic={100,200,10,20}}) local q=getCell():getGridSquare(100,100,0) local objects=q.getObjects q.getObjects=function(s) local l=objects(s) for i=0,l:size()-1 do local o=l:get(i) if o.getSprite and o:getSprite() then o.getAlpha=function() error("a mod") end end end return l end
 local z2=newChr("IsoZombie",98.95,100.15,2.3) z2.pose="stands" table.insert(Actors,z2) Player.x=97.8 Player.y=101.3 fire("OnWeaponHitCharacter",Player,z2,gun,1) fr(12) ok("a broken object leaves the colours free",Locked==false)
end