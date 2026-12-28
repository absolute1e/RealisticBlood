-- Three ways bodies fall: "none" the ragdoll of the game is off, "game" its own ragdoll, "limbs" the mod RealLimbs (its physics writes the
-- bones, the game never calls it a ragdoll). TASK_FIX4 item D and TASK_FIX5. RealLimbs is only imitated after its published API.
local R=RealisticBlood setTick(1/60) local L=0.61237/1.5 local MODE="none" local bad=0
local function ok(n,c,...) if not c then bad=bad+1 end print((c and "ok   " or "FAIL ")..n,...) end
local Chr=getmetatable(Player) local plain=Chr.bone3
-- bx, by, bh: how far the bones are from where the character says it is
function Chr:bone3(b) local x,y,h=plain(self,b) return x+(self.bx or 0),y+(self.by or 0),h+(self.bh or 0) end
-- while RealLimbs lets a body fall the game does not count it as lying on the ground
local state=Chr.getCurrentStateName function Chr:getCurrentStateName() if self.limb and self.limb~="lying" and not self.dead then return "" end return state(self) end
local core=getCore function getCore() local c=core() c.getOptionUsePhysicsHitReaction=function() return MODE~="none" end return c end
local BONE={pelvis=2,gut=3,chest=4,neck=5,head=6,armL=8,forearmL=9,armR=14,forearmR=15,thighL=20,shinL=21,footL=22,thighR=24,shinR=25,footR=26,legL=20,legR=24}
-- how: "on", "off" (installed, switched off), "old" (without RealLimbs_has and the calls of version 4), "broken" (every call fails), nil (not installed)
local function api(how)
 RealLimbs_on,RealLimbs_apiVersion,RealLimbs_has,RealLimbs_state,RealLimbs_inBody,RealLimbs_partPos,RealLimbs_partVel,RealLimbs_bodyPos=nil,nil,nil,nil,nil,nil,nil,nil
 local mods=how and {"ZombieBuddy","RealLimbs","RealisticBlood"} or {"RealisticBlood"}
 function getActivatedMods() return {size=function() return #mods end,get=function(_,i) return mods[i+1] end,contains=function(_,n) for _,m in ipairs(mods) do if m==n then return true end end return false end} end
 if not how then return end
 local function f(g) if how=="broken" then return function() error("RealLimbs changed") end end return g end
 local function has(z) return how~="off" and z and z.limb~=nil end
 RealLimbs_on=f(function() return how~="off" end) RealLimbs_apiVersion=f(function() return how=="old" and 1 or 5 end)
 RealLimbs_state=f(function(z) return has(z) and (z.dead and "dead" or z.limb) or "none" end) RealLimbs_inBody=f(function(z) return has(z) end)
 RealLimbs_partPos=f(function(z,p) if has(z) and BONE[p] then local x,y,h=z:bone3(BONE[p]) return x,y,z.z+h*L end end)
 if how=="old" then return end
 RealLimbs_has=f(function() return true end) RealLimbs_bodyPos=f(function(z) return RealLimbs_partPos(z,"pelvis") end)
 RealLimbs_partVel=f(function(z,p) if has(z) then return z.vx or 0,z.vy or 0,0 end end)
end
local function mode(m) MODE=m api(m=="limbs" and "on" or nil) end
local W,Pi=weapon("none",2,true,true),weapon("none",1,true,false)
local function hitz(z,w,re) Player.x=z.x+2 Player.y=z.y Player.angle=math.pi z.reaction=re z.hitHead=re=="ShotHeadFwd" and 1 or 0 for i=1,(w==W and 7 or 1) do fire("OnWeaponHitCharacter",Player,z,w,1) end end
local function setup(sd) seed(sd) clear() run(.2) end local function pools() return ALL("p") end
local AT={ShotHeadFwd={6,7},ShotChest={4,5},ShotLegL={20,21}}
local function off(b,re,p) local best=9 local l=AT[re] for k=0,10 do local ax,ay=b:bone3(l[1]) local bx,by=b:bone3(l[2]) best=math.min(best,math.sqrt((p.x-ax-(bx-ax)*k/10)^2+(p.y-ay-(by-ay)*k/10)^2)) end return best end
local LAST=0
local function go(sec,f) for i=1,math.floor(sec*60+.5) do if f then f(i/60) LAST=R.now end run(1/60) end end
-- what each mode says about a body in motion and one that has come to rest
local function moving(z,low) z.floor=low if MODE=="game" then z.ragdoll=true elseif MODE=="limbs" then z.limb="falling" else z.knocked=not z.dead end end
local function kill(z,w,re) hitz(z,w,re) z.dead=true if MODE=="limbs" then z.limb="falling" elseif MODE=="game" then z.ragdoll=true end fire("OnZombieDead",z) end
-- The body lies still from now on. The game makes the corpse once its ragdoll is over; RealLimbs lets it wait a little; without either it comes at once.
local function corpse(z,w) go(w or MODE=="game" and .5 or .3) z.ragdoll,z.knocked=false,false z.x,z.y=z.x+(z.bx or 0),z.y+(z.by or 0) z.bx,z.by=0,0
 local b=newChr("body",z.x,z.y,z.angle) b.pose,b.front,b.z,b.bh=z.pose,z.front,z.z,z.bh b.md={} for k,v in pairs(z:getModData()) do b.md[k]=v end z.gone=true table.insert(Actors,b) fire("OnDeadBodySpawn",b) z.limb=nil return b end
local function zombie(a) local z=newChr("IsoZombie",100.5,100.5,a or 0) table.insert(Actors,z) return z end
POSES.kick1={hip=.09,tilt={-1.57,-1.57,-1.57,-1.57},leg={{1.2,2.0},{1.5,1.6}}} POSES.kick2={hip=.09,tilt={-1.57,-1.57,-1.57,-1.57},leg={{1.57,1.57},{1.1,2.1}}}
local function start() return pools()[1] and pools()[1].born or 0 end

for _,m in ipairs({"none","game","limbs"}) do mode(m)
 -- 1 an ordinary death
 local worst,soon,late,many=0,99,0,0 for d=0,7 do for re in pairs(AT) do setup(d+1) local z=zombie(d*.8) kill(z,Pi,re) z.pose="falling" go(.4,function() z.x=z.x-.6/60 end) moving(z,true) z.pose="dropping" go(.4,function() z.x=z.x-.5/60 end) z.pose="back" local b=corpse(z) run(6)
  local p=pools() if #p~=1 then many=many+1 else worst=math.max(worst,off(b,re,p[1])) soon=math.min(soon,start()-LAST) late=math.max(late,start()-LAST) end end end
 ok(m..": one puddle under the wound, a second after the body stopped",many==0 and worst<.16 and soon>=.99 and late<2.6,string.format("off %.2f, starts %.2f to %.2f s after the last movement, wrong number %d",worst,soon,late,many))
 -- 2 on a moving car for ten seconds
 if m~="none" then setup(2) local z=zombie() kill(z,Pi,"ShotChest") z.pose="back" moving(z,true) go(10,function() z.x=z.x+7/60 end) local on=#pools() z.pose="dropping" go(.5,function() z.x=z.x+2/60 end) z.pose="back" local b=corpse(z) run(6)
  ok(m..": carried by a car: nothing on the way, one where it fell",on==0 and #pools()==1 and off(b,"ShotChest",pools()[1])<.16,"on the way",on,"in the end",#pools())
  -- 3 the bones move, the character is told late
  setup(3) z=zombie() kill(z,Pi,"ShotChest") z.pose="back" moving(z,true) go(5,function() z.bx=(z.bx or 0)+.5/60 end) on=#pools() b=corpse(z) run(6)
  ok(m..": bones move while the character stands still",on==0 and #pools()==1 and off(b,"ShotChest",pools()[1])<.16,"too early",on,"in the end",#pools())
  -- 4 the last twitches
  setup(4) z=zombie() kill(z,Pi,"ShotChest") z.pose="falling" go(.5,function() z.x=z.x-.5/60 end) moving(z,true) go(4,function(t) z.pose=math.floor(t*3)%2==0 and "kick1" or "kick2" end) on=#pools() z.pose="back" b=corpse(z) run(6)
  ok(m..": legs still twitch",on==0 and #pools()==1,"too early",on,"in the end",#pools()) end
 -- 5 hurt and alive: staggers, falls, lies, gets up
 setup(5) local z=zombie() hitz(z,W,"ShotChest") z.pose="leans" if m=="limbs" then z.limb="standing" end go(1.5,function(t) z.x=z.x-.4/60 end) moving(z,false) z.pose="falling" go(.6,function() z.x=z.x-.5/60 end) z.floor=true z.pose="back" if m=="limbs" then z.limb="lying" end z.ragdoll=false run(6)
 local lay=#pools() z.floor,z.knocked=false,false z.rising=true z.pose="kneels" if m=="limbs" then z.limb="rising" end run(1) z.rising=false z.pose=nil z.limb=nil run(5) ok(m..": hurt, falls and gets up: no puddle",lay==0 and #pools()==0,lay,#pools())
 -- 6 the wound is where the bones are, also half way down
 local far,high,which=0,0,"" for _,pose in ipairs({"stands","leans","falling","dropping","kneels","back","front"}) do for d=0,3 do for _,part in ipairs({"head","chest","belly"}) do setup(6) z=zombie(d*1.6) z.pose=pose z.front=pose=="front" local hip=POSES[pose].hip
  if pose=="falling" or pose=="dropping" or pose=="kneels" then moving(z,hip<.5) elseif hip<.2 then z.floor=true if m=="limbs" then z.limb="lying" end elseif m=="limbs" then z.limb="standing" end if m=="limbs" then z.knocked=false end
  R.Body.asked=0 local p=R.Body.point(z,part,nil,Player) local lo,hi=part=="head" and 6 or part=="chest" and 4 or 2,part=="head" and 7 or part=="chest" and 5 or 3 local best,dz=9,9 for k=0,10 do local ax,ay,ah=z:bone3(lo) local bx,by,bh=z:bone3(hi) local x,y,h=ax+(bx-ax)*k/10,ay+(by-ay)*k/10,ah+(bh-ah)*k/10 local e=math.sqrt((p.x-x)^2+(p.y-y)^2) if e<best then best=e end dz=math.min(dz,math.abs(p.z-h*L)) end
  far=math.max(far,best) if dz>high then high=dz which=pose.." "..part end end end end
 ok(m..": wound on the body, seven poses",far<.16 and high<.1,string.format("%.2f tiles aside, %.2f floors up or down (worst: %s)",far,high,which))
 -- 7 lies on the bonnet of a parked car
 if m~="none" then setup(7) local v={getCurrentSpeedKmHour=function() return 0 end,isInBounds=function() return true end,getBloodIntensity=function() return 0 end,setBloodIntensity=function() end,getX=function() return 100.5 end,getY=function() return 100.5 end}
  local three={x=function() return 1 end,y=function() return 1 end,z=function() return 1 end} v.getScript=function() return {getExtents=function() return three end} end v.getLocalPos=function() return three end
  for x=98,102 do for y=98,102 do World.vehicles[x..","..y..",0"]=v end end z=zombie() kill(z,Pi,"ShotChest") z.pose="falling" go(.6,function() z.x=z.x-.3/60 end) moving(z,true) z.pose="back" z.bh=.75 corpse(z,1) run(6) ok(m..": on a parked car: no puddle on the ground",#pools()==0,#pools()) end
end
-- 7a a corpse on a car: when the car has gone it bleeds where it lies
for _,m in ipairs({"game","limbs"}) do mode(m) setup(7) local three={x=function() return 1 end,y=function() return 1 end,z=function() return 1 end}
 local v={getCurrentSpeedKmHour=function() return 0 end,isInBounds=function() return true end,getBloodIntensity=function() return 0 end,setBloodIntensity=function() end,getX=function() return 100.5 end,getY=function() return 100.5 end,getScript=function() return {getExtents=function() return three end} end,getLocalPos=function() return three end}
 for x=98,102 do for y=98,102 do World.vehicles[x..","..y..",0"]=v end end local z=zombie() kill(z,Pi,"ShotChest") z.pose="falling" go(.6,function() z.x=z.x-.3/60 end) moving(z,true) z.pose="back" local b=corpse(z,1) run(5) local on=#pools() World.vehicles={} run(6) ok(m..": the car drives off: one puddle where the body lies",on==0 and #pools()==1 and off(b,"ShotChest",pools()[1])<.2,on,#pools())
 -- 7b falls from the upper floor: the game still has it up there, its bones are down
 setup(9) World.upper=true for x=90,99 do for y=90,110 do World.holes[x..","..y..",1"]=true end end local notes={} local note=R.Effects.note R.Effects.note=function(x,y,zz,n) notes[n]={x=x,y=y,z=zz} end
 z=zombie() z.z=1 z.x=100.3 Player.z=1 kill(z,Pi,"ShotChest") z.pose="falling" moving(z,true) go(.6,function() z.bx=(z.bx or 0)-2.2/60 z.bh=(z.bh or 0)-1/L/36 end) z.pose="back" run(5) local p=pools()[1] local r=notes["at rest"] ok(m..": fell from the second floor: at rest and puddle on the ground, before there is a corpse",r and r.z==0 and p and p.z==0 and #pools()==1 and math.abs(r.x-(z.x+z.bx))<.1,r and r.z,p and p.z,#pools()) R.Effects.note=note World.upper=nil Player.z=0
 -- 7c thirty bodies at once: questions about bones in a frame
 setup(3) local list={} for i=0,29 do local q=newChr("IsoZombie",94+i%6*2,94+math.floor(i/6)*2,i) table.insert(Actors,q) q.dead=true q.floor=true q.ragdoll=m=="game" q.limb=m=="limbs" and "falling" or nil q.pose="back" q.vx,q.vy=.8,0 list[i]=q fire("OnWeaponHitCharacter",Player,q,Pi,1) fire("OnZombieDead",q) end run(.5)
 local g=getFakeAttacker() local most,sum,n,old=0,0,0,g.DoSwingCollisionBoneCheck local asked=0 g.DoSwingCollisionBoneCheck=function(...) asked=asked+1 return old(...) end for i=1,180 do asked=0 run(1/60) sum=sum+asked n=n+1 most=math.max(most,asked) end g.DoSwingCollisionBoneCheck=nil if g.DoSwingCollisionBoneCheck==nil then g.DoSwingCollisionBoneCheck=old end
 ok(m..": thirty bodies in motion",sum/n<260 and most<=760,string.format("questions a frame: average %.0f, most %d",sum/n,most)) end
-- 7d it has stopped, then its legs jerk once more in the same place: the puddle does not wait any longer. If it is pulled away it does
for _,m in ipairs({"game","limbs"}) do mode(m) for _,pull in ipairs({false,true}) do setup(4) local z=zombie() kill(z,Pi,"ShotChest") z.pose="falling" go(.5,function() z.x=z.x-.5/60 end) moving(z,true) z.pose="back" run(1/60) local t0=R.now run(.8)
  if pull then go(1.2,function() z.x=z.x+.4/60 z.bx=0 end) t0=R.now else for k=1,6 do z.pose=k%2==0 and "kick1" or "kick2" run(.2) end z.pose="back" end
  local n0=#pools() for i=1,300 do run(1/60) if #pools()>0 then break end end local w=pools()[1] and pools()[1].born-t0 or 99 ok(m..(pull and ": pulled away after it had stopped, waits anew" or ": legs jerk after it had stopped, the puddle comes in time"),pull and n0==0 and w>=.99 and w<2.4 or not pull and w>=.99 and w<2.4,string.format("%.2f s",w)) end end
-- 8 RealLimbs there in other ways, or not at all
for _,how in ipairs({"missing","off","old","broken"}) do MODE="game" api(how~="missing" and how or nil) setup(8) local fine,err=pcall(function() local z=zombie() if how=="old" then z.limb="falling" end kill(z,Pi,"ShotChest") z.pose="falling" go(.5,function() z.x=z.x-.5/60 end) moving(z,true) z.pose="back" corpse(z) run(6) end)
 ok("RealLimbs "..how..": works as usual",fine and #pools()==1,fine and #pools() or tostring(err)) end
-- 9 the log says at the start how bodies fall
local said="" local say=print for _,c in ipairs({{"none",nil,"ragdoll of the game off, RealLimbs no"},{"game",nil,"ragdoll of the game on, RealLimbs no"},{"limbs","on","ragdoll of the game on, RealLimbs on"},{"game","off","ragdoll of the game on, RealLimbs off"}}) do MODE=c[1] api(c[2]) said="" print=function(...) said=said..table.concat({...}," ").."\n" end fire("OnGameStart") print=say
 ok("log at the start: "..c[3],string.find(said,c[3],1,true)~=nil) end
-- 10 the second floor (it begins at x = 100), its edge, and stairs: the puddle is on the floor the body lies on. at: the hips, up: where the game counts it, want: the floor of the puddle
for _,m in ipairs({"none","game","limbs"}) do for _,c in ipairs({{"second floor, middle",104.5,1,1},{"second floor, at the edge",100.25,1,1},{"hangs over the edge, the middle of the body 0.2 out",99.79,1,1},{"hangs over the edge, 0.45 out",99.55,1,1},{"fell past the edge",98.9,0,0},{"far out, still counted to the second floor",98.9,1,0},{"on the stairs",103.5,.5,0,"stairs"},{"beside the opening of the stairs",104.2,1,1,"stairs"}}) do
 local wrong,none,out,n=0,0,0,0 for d=0,5 do for re in pairs(AT) do mode(m) setup(d+20) World.upper=true for x=90,99 do for y=90,110 do World.holes[x..","..y..",1"]=true end end if c[5] then for x=102,104 do World.stairs[x..",100,0"]=true World.holes[x..",100,1"]=true end end
  local z=zombie(d*1.05) z.x,z.y=c[2]+.5,100.5+(c[5] and c[3]==1 and .4 or 0) z.z=c[3]==0 and 1 or c[3] Player.z=1 kill(z,Pi,re) z.pose="falling" moving(z,true) go(.6,function() z.x=z.x-.5/36 end) z.pose="back" z.z=c[3] local b=corpse(z) run(6)
  local l=pools() n=n+1 if #l~=1 then none=none+1 elseif l[1].z~=c[4] then wrong=wrong+1 else local q=l[1] local tile=R.tile(math.floor(q.x),math.floor(q.y),q.z) if not tile.solid and not tile.stairs then out=out+1 end end World.upper=nil Player.z=0 end end
 ok(m..": "..c[1],wrong==0 and none==0 and out==0,"of "..n,"on the wrong floor",wrong,"not one puddle",none,"in the air",out) end end
print(bad==0 and "ok   all three modes" or "FAIL "..bad.." of the three modes")
