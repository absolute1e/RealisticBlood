-- The game's own blood on walls while the mod is on: none after a shot, a blow that does not kill, or a car. The rules of the game are those of IsoGameCharacter 42.23:
-- hitConsequences asks a property of the weapon if the zombie lives, everything else the option BloodLevel.
local R=RealisticBlood
setTick(1/60)
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local splats=0
local function level() return getSandboxOptions():getOptionByName("BloodLevel"):getValue() end
local function hit(z,w,kills) fire("OnWeaponSwing",Player,w) fire("OnWeaponHitCharacter",Player,z,w,1) if not kills then if w:isSplatBloodOnNoDeath() then splats=splats+1 end elseif level()>1 then splats=splats+1 end end
seed(3) clear() World.defaultMat="Wood" for i=94,107 do wallN(i,98) end run(.3) Player.x=100.5 Player.y=102
local start=level()
local kinds={weapon("none",2,true,true),weapon("none",1,true,false),weapon("Blunt",1.5,false),weapon("Axe",2,false)}
for i=1,40 do local z=newChr("IsoZombie",100.5,99.4,i) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) hit(z,kinds[i%4+1],i%3==0) run(i%5==0 and 14 or .4) z.gone=true end
ok("no blood of the game on walls: shots and blows",splats==0,splats)
run(20) local back=0 for _,w in ipairs(kinds) do if w:isSplatBloodOnNoDeath() then back=back+1 end end
ok("afterwards everything is as it was",level()==start and back==4,level(),start,back)
splats=0 local speed=30 Player.getVehicle=function() return {getCurrentSpeedKmHour=function() return speed end,getX=function() return 100 end,getY=function() return 104 end} end
run(1) if level()>1 then splats=splats+1 end ok("run over by a car: none",splats==0,splats)
speed=0 run(6) ok("the car stands: the option is back",level()==start,level()) Player.getVehicle=function() return nil end
-- the game is paused or saved in the middle of a fight
local z=newChr("IsoZombie",100.5,99.4,1) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) fire("OnWeaponHitCharacter",Player,z,kinds[1],1) local low=level()==1 and not kinds[1]:isSplatBloodOnNoDeath() R.restoreVanilla()
ok("a save in the middle of a fight has the player's own settings",low and level()==start and kinds[1]:isSplatBloodOnNoDeath())
