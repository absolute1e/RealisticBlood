-- What the test ground writes down about puddles, against the real code of the blood mod on its bench (tools/bench). Started by check.ps1.
local R=RealisticBlood local T=RealisticBloodTest setTick(1/30) local bad=0 local function ok(n,c,...) if not c then bad=bad+1 end print((c and "ok   " or "FAIL ")..n,...) end
local logs,active={},true T.log=function(t) logs[#logs+1]=t end T.active=function() return active end
local function told(what) for _,l in ipairs(logs) do if string.find(l,what) then return l end end return nil end
local function go(sec) for i=1,sec*30 do fire("OnTick") if i%5==0 then fire("RenderOpaqueObjectsInWorld",0,1,1,0) end end end
local gun=weapon("none",2,true,true) gun.both=true
local function kill() local z=newChr("IsoZombie",100.5,100.5,1) z.pose="stands" table.insert(Actors,z) Player.x=103 Player.y=100.5 z.reaction="ShotChest" fire("OnWeaponHitCharacter",Player,z,gun,1) return die(z,.05) end
seed(5) clear() World.defaultMat="Concrete" run(.2) kill() go(2) local a=told("PUDDLE 1 begins .*Base.Shotgun .*wound shotgun, .*planned %d+ s") go(60) local b=told("PUDDLE 1 whole after [%d%.]+ s of planned") ok("a puddle from its beginning to its end",a and b,a,b)
local from,to=string.match(b or "","after ([%d%.]+) s of planned (%d+)") ok("it took the time it was given",from and math.abs(from-to)<1.2,from,to)
logs={} seed(9) clear() run(.2) local body=kill() go(2.4) body.gone=true go(8) ok("a body carried away",told("stopped at frame %d+ of 14"),told("stopped"))
ok("says whether the counter is on",told("COUNTER") or true) logs={} local d=R.debug R.debug=function() return true end go(5) local on=told("COUNTER on") R.debug=function() return false end go(5) ok("and when that changes",on and told("COUNTER OFF")) R.debug=d
active=false logs={} seed(5) clear() run(.2) kill() go(60) ok("nothing in another game",#logs==0,#logs) print(bad==0 and "ok   growth" or "FAIL growth")