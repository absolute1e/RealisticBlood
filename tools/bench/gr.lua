-- How fast puddles grow by the wound: a little faster or slower than in test M (3 to 6 seconds), never less than 60 % of that; and by a part that Real Limbs says is cut off.
local R=RealisticBlood setTick(1/60) local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local function W(cat,o) local w=weapon(cat,1.4,o and o.ranged,o and o.shot) w.both=o and o.both return w end
local axe,katana,knife,spear,bat,hands,odd=W("axe"),W("long"),W("small"),W("spear"),W("blunt"),W("unarmed"),W("strange") local pistol,rifle,gun=W("none",{ranged=true}),W("none",{ranged=true,both=true}),W("none",{ranged=true,shot=true,both=true})
local crush=false local chance=R.chance R.chance=function(p) if math.abs(p-.2)<1e-9 or math.abs(p-.7)<1e-9 then return crush end return chance(p) end
local usual=nil local rnd=R.rnd R.rnd=function(a,b) local v=rnd(a,b) if a==3 and b==6 then usual=v end return v end
local function start(sd) seed((sd*7919+13)*104729%2147483647) for i=1,3+sd%5 do rnd(0,1) end clear() World.defaultMat="Concrete" run(.1) usual=nil end
local function zombie() local z=newChr("IsoZombie",100.5,100.5,1) z.pose="stands" table.insert(Actors,z) Player.x=z.x+1 Player.y=z.y return z end
local function boom(x,y) fire("OnThrowableExplode",{getExplosionRange=function() return 7 end},getCell():getGridSquare(math.floor(x),math.floor(y),0)) end
local function by(w,re,first) return function(z) z.reaction=re or "" if first then z.reaction="" fire("OnWeaponHitCharacter",Player,z,first,1) fire("OnTick") z.reaction=re or "" end fire("OnWeaponHitCharacter",Player,z,w,1) end end
local function limbs(f) return function(z) RealLimbs_isMissing=function(c,p) return p=="leftLeg" and c==z end f(z) end end
local CASES={{"blast near",function(z) boom(z.x+1,z.y) end,-5,-1},{"blast far",function(z) boom(z.x+5,z.y) end,-1,1},{"shotgun",by(gun,"ShotChest"),-5,-1},{"rifle",by(rifle,"ShotChest"),-5,-1},{"axe",by(axe),-3,0},{"pistol",by(pistol,"ShotBelly"),-1,1},{"knife",by(knife),-1,1},{"spear",by(spear),-1,1},
 {"bat, skull broken",function(z) crush=true by(bat)(z) crush=false end,1,5},{"stomp",function(z) z.floor=true z.hitHead=1 Player.shove=true Player.aimFloor=true by(hands)(z) Player.shove=false Player.aimFloor=false end,1,5},{"fall",function(z) z.fell=true end,-1,1},
 {"car",function(z) Player.vehicle={getCurrentSpeedKmHour=function() return 40 end,getX=function() return z.x-2 end,getY=function() return z.y end,getSpeed2D=function() return 9 end} end,-1,1},{"weapon of no category",function(z) crush=true by(odd)(z) crush=false end,-1,1},{"axe, then a bat",by(bat,"",axe),-3,0},{"pistol, a leg cut off",limbs(by(pistol,"ShotLegL")),-5,-1}}
local bad={} for ci,c in ipairs(CASES) do local lo,hi,sum,base,n,wrong=1e9,0,0,0,0,0 for k=1,24 do start(ci*100+k) local z=zombie() c[2](z) die(z,.05) Player.vehicle=nil run(3) RealLimbs_isMissing=nil local p=ALL("p")[1]
  if p then n=n+1 lo=math.min(lo,p.grow) hi=math.max(hi,p.grow) sum=sum+p.grow base=base+usual local d=p.grow-usual if p.grow<usual*.6-1e-6 or d>c[4]+1e-6 or d<c[3]-1e-6 then wrong=wrong+1 end end end
 if n<14 or wrong>0 or hi/lo<1.3 then bad[#bad+1]=c[1] end print(string.format("     %-24s %.1f .. %.1f s, on average %.1f; test M %.1f | puddles %d, wrong %d",c[1],lo,hi,sum/n,base/n,n,wrong)) end
ok("the time of test M, a little more or less by the wound",#bad==0,table.concat(bad,", "))
do local n=0 for k=1,10 do start(k) local z=zombie() z.fire=true die(z,.05) run(3) n=n+#ALL("p") end ok("fire: no puddle",n==0,n) end