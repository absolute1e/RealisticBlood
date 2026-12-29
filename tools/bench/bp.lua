-- Pictures of blows with a bat, for bp.py. Near: twelve blows, each alone on a clean floor: three times the first, second and third blow and the last one to the head.
-- Far: a road with three zombies that got four blows each and died.
local R=RealisticBlood setTick(1/60) local tag=string.match(R.VERSION,"test (%u)") or "M" local bat=weapon("Blunt",1.5,false)
local function frame(n) for i=1,n do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end end
local function wipe() local all={} R.Store.each(false,function(m) all[#all+1]=m end) for _,m in ipairs(all) do R.Store.remove(m) end end
for k=0,11 do local n=math.floor(k/3)+1 seed(500+k*17) clear() World.defaultMat="Concrete" run(.2) local z=newChr("IsoZombie",100.5,100.5,k*1.3) z.pose="stands" table.insert(Actors,z) Player.x=101.6 Player.y=100.9
  for b=1,n do z.reaction="" if b==n then for i=1,#R.Wounds.wounds() do R.Wounds.wounds()[i].owed=0 end wipe() end if b==4 then Player.crit=true end
    fire("OnWeaponHitCharacter",Player,z,bat,1) if b==4 then local start=R.Pools.start R.Pools.start=function() end die(z,.05) frame(120) R.Pools.start=start else frame(75) end end
  Player.crit=false Player.x=130 frame(1) snap("shots/bp_"..tag.."_"..k..".txt") end
-- the skull of the first one breaks and those of the others do not, the same in each version (the chance of it is 0.2 with this bat)
bat=weapon("Blunt",1.4,false) local breaks,chance=false,R.chance R.chance=function(p) if math.abs(p-.2)<1e-9 then return breaks end return chance(p) end
seed(77) clear() World.defaultMat="Concrete" run(.2)
for k=0,2 do local z=newChr("IsoZombie",97.5+k*3.1,99+k%2*2.6,k*2) z.pose="stands" table.insert(Actors,z) breaks=k==0 for b=1,4 do Player.x=z.x+1.1 Player.y=z.y+(k-1)*.6 fire("OnWeaponHitCharacter",Player,z,bat,1) if b==4 then die(z,.05) z.gone=true end frame(60) z.x=z.x+(b<4 and .12 or 0) end frame(120) end
Player.x=104 Player.y=97 frame(900) snap("shots/bp_"..tag.."_far.txt") print("ok   pictures "..tag)
