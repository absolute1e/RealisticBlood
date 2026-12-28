-- No run on a wall without the drop or the splash it came out of: after 25, 200 and 600 seconds, after a save and a load, with many shots at one place, on walls, window frames and
-- glass. Looks only at what can be seen: is there a drop or a splash at the upper end of each run? So it judges older versions too.
local R=RealisticBlood setTick(1/30)
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local LEVEL=2.45
local function faces() local t={} R.Store.each(false,function(m) if m.axis then t[#t+1]=m end end) return t end
local function strength(m) local s=R.stage(m) if not s then return 0 end return (1-R.washed(m,m.tile))*(s.fresh and 1 or m.small and 1-s.eaten/15 or 1) end
local function box(m) if m.kind=="wall" then return m.along*64,m.across*192/LEVEL end local s,c=math.abs(math.sin(m.angle)),math.abs(math.cos(m.angle)) local tail=m.look>=8 and m.look<16 or m.look>=20 local th=m.across*(tail and .35 or .85) return (m.along*.9*c+th*s)*64,(m.along*.9*s+th*c)*192/LEVEL end
local function sx(m) return (m.x-m.y)*64 end local function sy(m) return (m.x+m.y)*32-m.z*192 end
-- runs without anything above, and by how much a run is stronger than what it hangs on
local function look() local l=faces() local lone,n,more,drops=0,0,0,0 for _,m in ipairs(l) do if (m.kind=="run" or m.kind=="trail") and m.len>.01 and strength(m)>.03 then n=n+1 local best=0
  for _,s in ipairs(l) do if (s.kind=="spot" or s.kind=="wall") and math.abs(s.x-m.x)+math.abs(s.y-m.y)<1.2 then local w,h=box(s) if math.abs(sx(s)-sx(m))<w+2 and math.abs(sy(s)-sy(m))<h+2 then best=math.max(best,strength(s)) end end end
  -- the part on the lower floor hangs on the upper one
  for _,s in ipairs(l) do if s~=m and s.kind=="trail" and math.abs(s.x-m.x)+math.abs(s.y-m.y)<.01 and math.abs(s.bottom-m.z)<.01 then best=1 end end
  if best<.03 then lone=lone+1 end more=math.max(more,strength(m)-best) end if m.kind=="spot" and strength(m)>.03 then drops=drops+1 end end return lone,n,more,drops end
local calls=0 local real=Renderer.renderPoly Renderer.renderPoly=function(...) calls=calls+1 return real(...) end
local function draw() fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
local function pass(s) for i=1,math.floor(s*30) do fire("OnTick") if i%8==0 then draw() end end end
local function rest() for i=1,3 do draw() end calls=0 draw() return calls end
local function fight(shots,place) for k=1,shots do local gun=k%2==0 local z=newChr("IsoZombie",place or 96.5+(k*37%70)/10,99.1,k) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) Player.x=z.x for i=1,(gun and 9 or 1) do fire("OnWeaponHitCharacter",Player,z,weapon("none",gun and 2 or 1,true,gun),1) end z.gone=true pass(1.2) end Player.x=100.5 end
local function check(name) local lone,n,more,drops=look() ok(name,n>0 and lone==0 and more<.12,"runs",n,"without anything above",lone,string.format("drops %d, images %d",drops,rest())) end
local function reload() fire("OnSave") local w,e=World.walls,World.edges fire("OnGameStart") World.walls,World.edges=w,e pass(.5) end
for _,s in ipairs({{"wall",false},{"windows",true}}) do seed(21) clear() World.defaultMat="Concrete" for x=85,115 do if s[2] and x%2==0 then edge("N",x,98,x%4==0 and "frame" or "window") else wallN(x,98) end end run(.2) Player.x=100.5 Player.y=102.5
  fight(15) pass(25) check(s[1]..": after 25 s") pass(175) check(s[1]..": after 200 s") reload() check(s[1]..": saved and loaded") pass(400) check(s[1]..": after 600 s") reload() pass(200) check(s[1]..": loaded once more, 200 s later") end
-- ten times as much blood at one place: old splashes make room, their runs go with them, slowly
seed(5) clear() World.defaultMat="Concrete" for x=85,115 do wallN(x,98) end run(.2) Player.x=100.5 Player.y=102.5 local lone,jump=0,0 local was={}
for k=1,24 do fight(1,100.4) for i=1,12 do pass(.1) local a=look() lone=lone+a for _,m in ipairs(faces()) do was[m]=strength(m) end pass(.1) for m,v in pairs(was) do if (m.kind=="run" or m.kind=="trail") and m.len>.02 then local now=m.gone and 0 or strength(m) if v-now>.2 then jump=jump+1 end end end was={} end end
ok("24 shots at one place: a run goes with its splash, and slowly",lone==0 and jump==0,"alone",lone,"gone at once",jump) pass(120) check("24 shots at one place, two minutes later")
-- a save of an older version: the runs do not say what they came out of, and some of the drops had vanished
seed(9) clear() World.defaultMat="Concrete" for x=85,115 do wallN(x,98) end run(.2) Player.x=100.5 Player.y=102.5 fight(8) pass(20) fire("OnSave") local d=ModData.getOrCreate("RealisticBlood").faces local F,out,taken=31,{},0
for i=1,#d,F do local run=d[i]==4 or d[i]==7 if run then d[i+16]=0 end if d[i]==1 and taken<6 then taken=taken+1 else for k=0,F-1 do out[#out+1]=d[i+k] end end end ModData.getOrCreate("RealisticBlood").faces=out local w=World.walls fire("OnGameStart") World.walls=w pass(.5) check("a save of an older version")
-- rain takes them away together
seed(4) clear() World.defaultMat="Concrete" for x=85,115 do wallN(x,98) end run(.2) Player.x=100.5 Player.y=102.5 fight(8) pass(200) local alone,apart,first=0,0,nil for i=1,24 do R.rain=R.rain+.05 pass(.5) local a,n,more=look() first=first or n alone=alone+a apart=math.max(apart,more) end local _,left=look() ok("rain washes them away together",alone==0 and first>5 and left==0 and apart<.12,"runs before",first,"alone",alone,"left",left,string.format("most apart %.2f",apart))
