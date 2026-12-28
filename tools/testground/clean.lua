-- The button "take all blood away" of the test ground against the real code of the blood mod, on its bench (tools/bench). Started by check.ps1.
local R=RealisticBlood local T=RealisticBloodTest setTick(1/60) local bad=0 local function ok(n,c,...) if not c then bad=bad+1 end print((c and "ok   " or "FAIL ")..n,...) end
local W=weapon("none",2,true,true)
local function shoot(x,y,dead) local z=newChr("IsoZombie",x,y,0) table.insert(Actors,z) Player.x=x+5 Player.y=y Player.angle=math.pi z.reaction="ShotChest" for i=1,8 do fire("OnWeaponHitCharacter",Player,z,W,1) end if dead then z.dead=true z.pose="back" z.floor=true fire("OnZombieDead",z) end return z end
local function left() return R.Store.count(false)+R.Store.count(true),R.Floor.count end
seed(5) clear() World.defaultMat="Wood" run(.2)
for i=1,6 do local z=shoot(100.5+i,100.5+i*2,true) run(.6) die(z,.3) end run(6) settle() local n,hung=left() ok("there is blood",n>40 and hung>40,n,hung)
-- in the middle of everything: drops in the air, a body whose puddle is still to come, one that bleeds alive
local z=shoot(104.5,104.5,true) shoot(108.5,104.5,false) run(.1) T.cleanMod() local a,b=left() ok("all of it is gone",a==0 and b==0,a,b)
local body=newChr("body",z.x,z.y,0) body.md=z:getModData() fire("OnDeadBodySpawn",body) run(8) settle() a,b=left() ok("nothing comes back",a==0 and b==0,a,b)
fire("OnSave") fire("OnGameStart") run(1) settle() a=left() ok("nor after saving and loading",a==0,a)
Actors={} shoot(103.5,103.5,true) run(3) settle() a,b=left() ok("and new blood is made as before",a>5 and b>5,a,b)
print(bad==0 and "ok   cleaning" or "FAIL "..bad.." of cleaning")
