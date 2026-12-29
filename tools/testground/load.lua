-- The "Load" of the test ground against the real code of the blood mod, on its bench (tools/bench). Started by check.ps1. The clock is ours: 16 ms a frame, and what a part costs is made up.
local R=RealisticBlood local T=RealisticBloodTest setTick(1/60) local bad=0 local function ok(n,c,...) if not c then bad=bad+1 end print((c and "ok   " or "FAIL ")..n,...) end
local clock,logs,said,pace=1e9,{},{},.002 function getTimestampMs() clock=clock+pace return math.floor(clock) end
T.log=function(t) pace=.002 logs[#logs+1]=t end T.say=function(k) said[#said+1]=k end T.active=function() return true end T.go=function(p) Player.x=p.x+p.player[1]+.5 Player.y=p.y+p.player[2]+.5 pace=20 end T.clear=function() T.cleanMod() end T.mode=function() return "bench" end T.text=function(k,a) return k..tostring(a or "") end
-- pace: while the control is weighed the clock runs, so that it stays small here
local wall=nil for _,p in ipairs(T.plots) do if p.id=="wall" then wall=p end end wall.x,wall.y=94,92      -- where the camera of the bench looks
seed(7) clear() World.defaultMat="Concrete" for i=1,10 do wallN(wall.x+i,wall.y+2) end run(.2)
local stall=nil local function frame() clock=clock+14 fire("OnTick") if stall=="game" then clock=clock+90 end fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") stall=nil end
local function told(what) for _,l in ipairs(logs) do if string.find(l,what,1,true) then return l end end end
local function marks() local n,s={},"" R.Store.each(false,function(m) local k=(m.axis and "wall " or "floor ")..m.kind n[k]=(n[k] or 0)+1 end) local l={} for k,v in pairs(n) do l[#l+1]=k.." "..v end table.sort(l) return table.concat(l,", ") end
local rnd,lap=R.rnd,R.Meter.lap
local function go(at) logs={} said={} T.startLoad() local seen,f=nil,0 while T.loadText() and f<9000 do f=f+1 if at and at[f] then stall=at[f] end frame() if f==3400 then seen=marks() end end return seen,f end
local a,f=go() local b=go() local function total(s) local n=0 for v in string.gmatch(s," (%d+)") do n=n+tonumber(v) end return n end ok("it ends by itself, after some 93 s",f>5000 and f<7000 and said[1]=="LoadDone",f) ok("nearly the same blood both times",total(a)>150 and math.abs(total(a)-total(b))<=total(a)*.1,total(a),total(b))
ok("everything is put back",R.rnd==rnd and R.Meter.lap==lap and not T.loadText()) ok("clean in the end",R.Store.count(false)==0,R.Store.count(false))
ok("four phases in the log",told("LOAD empty wall, ALL") and told("LOAD shots, ALL") and told("LOAD bloody wall, ALL") and told("LOAD clean again, ALL") and not string.find(told("LOAD bloody wall, ALL"),"calls 0",1,true) and not told("LONG FRAME"))
-- a stall inside the drawing of the mod, and one of the game: it has to tell them apart
local ground=R.Render.lying local count=0 R.Render.lying=function(...) count=count+1 if count==2600 or count==3000 then clock=clock+150 end return ground(...) end
go({[2800]="game"}) R.Render.lying=ground local n=0 for _,l in ipairs(logs) do if string.find(l,"LONG FRAME",1,true) then n=n+1 end end
ok("a stall of the mod is told from one of the game",n==3 and told("most of it in the mod 2, the control 0, the game 1"),n) print("     "..tostring(told("LONG FRAME"))) print("     "..tostring(told("LOAD bloody wall, ALL")))
-- left in the middle
T.startLoad() for i=1,1500 do frame() end T.active=function() return false end frame() ok("left in the middle: put back as well",not T.loadText() and R.rnd==rnd and R.Meter.lap==lap)
-- without the blood mod: only the empty wall, a minute
T.active=function() return true end local start,probe=T.startLoad,nil T.startLoad=function() RealisticBlood=nil start(probe) RealisticBlood=R end local _,g=go({[1500]="game"}) ok("without the blood mod: the empty wall for 60 s and nothing else",g>3000 and g<4500 and said[1]=="LoadDone" and told("blood mod none") and told("LOAD empty wall, ALL") and told("LOAD empty wall 55-60 s") and not told("LOAD shots") and told("most of it in the mod 0, the control 0, the game 1"),g)
probe=false go({[1500]="game"}) ok("the same without the control",told("control 0 rounds") and told("LOAD empty wall, ALL") and told("the control 0, the game 1") and said[1]=="LoadDone")
print(bad==0 and "ok   load" or "FAIL "..bad.." of load")
