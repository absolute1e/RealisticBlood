-- Small things: mist over floors of every colour (pictures ms_*, put together by ms.py), and blood on tiles with pale joints.
local R=RealisticBlood setTick(1/60)
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local W=weapon("none",2,true,true)
for _,m in ipairs({"Wood","Tiles","Ceramic","Grass","Carpet","Snow"}) do
 seed(5) clear() if m=="Snow" then World.snow=true else World.defaultMat=m end run(.2) Player.x=103.5 Player.y=100.5
 local z=newChr("IsoZombie",101.5,100.5,0) z.reaction="ShotHeadFwd" z.pose="stands" table.insert(Actors,z)
 for i=1,4 do fire("OnWeaponHitCharacter",Player,z,W,1) end
 for i=1,16 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end snap("shots/ms_"..m..".txt")
end
if not R.MATERIALS.Tiles then return end
-- the same blood on concrete and on tiles
local function lay(m) seed(3) clear() World.defaultMat=m run(.2) Player.x=100 Player.y=100 for d=0,59 do R.Drops.fan(d%2==0 and "burst" or "spray",R.tile(100,100,0),100.5,100.5,math.cos(d),math.sin(d),R.now) end run(.5)
 local n,h,two=0,0,0 R.Store.each(false,function(k) n=n+1 if k.hung then h=h+#k.hung for _,p in ipairs(k.hung) do if p.second then two=two+1 end end end end) return n,h,two end
local n1,h1,t1=lay("Concrete") local n2,h2,t2=lay("Tiles") local n3,h3,t3=lay("Ceramic")
ok("concrete: laid once",t1==0,n1,h1) ok("tiles without a material: laid twice",t2*2==h2 and t2>200 and n1==n2,n2,h2,t2) ok("tiles: laid twice",t3*2==h3 and t3>200,n3,h3)
-- the limit of a tile counts marks, not pictures
local function pile(m) seed(3) clear() World.defaultMat=m run(.2) Player.x=100 Player.y=100 for d=0,199 do R.Drops.mark(100.2+d%7*.1,100.2+d%11*.06,0,1) if d%5==4 then run(.3) end end run(1) local here={} local c=0
 R.Store.each(false,function(k) for _,p in ipairs(k.hung or {}) do if p.at.cell.x==100 and p.at.cell.y==100 and p.layer==1 and not here[k] then here[k]=true c=c+1 end end end) return c end
local most=R.Floor.MOST_ON_TILE R.Floor.MOST_ON_TILE=8 local a,b=pile("Concrete"),pile("Tiles") R.Floor.MOST_ON_TILE=most ok("as many marks on a tile as on concrete",a==b and a==8,a,b)
-- nothing is left behind: when it dries, and when it is removed
lay("Tiles") setTick(1) run(3000) local bad=0 R.Store.each(false,function(k) local f={} for _,p in ipairs(k.hung or {}) do local key=p.layer.." "..p.at.cell.x.." "..p.at.cell.y f[key]=(f[key] or 0)+(p.second and 100 or 1) end for _,v in pairs(f) do if v~=101 then bad=bad+1 end end end)
ok("dry: every picture still has its pair",bad==0,bad) R.Store.each(false,function(k) R.Floor.takeDown(k) end) ok("all taken down",R.Floor.count==0,R.Floor.count)
seed(3) clear() World.defaultMat="Tiles" setTick(1/30) run(.2) R.Pools.restore({x=100.5,y=100.5,z=0,kind="pool",shape=2,flip=1,dx=1,dy=0,scale=.9,born=R.now-60,grow=4,dry=400,wash=0,dryAt=0,mat=R.tile(100,100,0).mat}) Player.x=101 Player.y=101 for i=1,60 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end local p2,pn=0,0 R.Store.each(true,function(k) for _,p in ipairs(k.hung or {}) do pn=pn+1 if p.second then p2=p2+1 end end end) ok("puddles are laid once",p2==0 and pn>0,pn)
