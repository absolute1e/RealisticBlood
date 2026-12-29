RealisticBlood.growSpeed=function() return 15 end local R=RealisticBlood setTick(1/60) local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end local W=weapon("none",2,true,true) local function fr(n) for i=1,n do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end end
local function hanging() local n,a=0,0 for x=88,112 do for y=88,112 do local q=getCell():getGridSquare(x,y,0) if q.fo then n=n+#q.fo.at end end end return n end
seed(5) clear() run(.2) for k=0,3 do local z=newChr("IsoZombie",102.5+k%2*2,102.5+math.floor(k/2)*2.5,k) table.insert(Actors,z) z.reaction="ShotHeadFwd" Player.x=z.x+2 Player.y=z.y for i=1,7 do fire("OnWeaponHitCharacter",Player,z,W,1) end fr(60) die(z,.05) end fr(600)
local n0,c0=hanging(),R.Floor.count ok("what hangs is what the mod counts",n0==c0,n0,c0)
-- the chunk 104..111 is unloaded and comes back with new floor objects
for x=104,111 do for y=104,111 do local q=getCell():getGridSquare(x,y,0) q.fo=nil end end fire("LoadChunk",{getGridSquare=function(_,x,y,z) return getCell():getGridSquare(104+x,104+y,z) end}) fr(120)
ok("chunk came back, blood is there again",hanging()>=n0 and R.Floor.count==hanging(),hanging(),R.Floor.count,n0)
-- a new floor is built under a puddle
local p=ALL("p")[1] local cell=p.hung[1].at.cell cell.square.fo=nil local before=hanging() fr(3000) ok("new floor gets the blood of its marks",#(cell.square.fo and cell.square.fo.at or {})>0,before,hanging())
-- quality there and back
local function seen() local n=0 R.Store.each(false,function(m) if m.hung then for _,p in ipairs(m.hung) do if p.layer==1 then n=n+1 end end end end) return n end
local m0,h0=R.Store.count(false),seen() for _,q in ipairs({1,3,1,2}) do Opts.quality.value=q fr(120) end ok("quality there and back: old blood stays",R.Store.count(false)==m0 and seen()==h0,m0,R.Store.count(false),h0,seen())
-- guard: not in the first ten seconds, only below 50 for two seconds, back above 60
seed(1) clear() FPS=20 for i=1,500 do fire("OnTick") end local a=R.load FPS=55 for i=1,300 do fire("OnTick") end local b=R.load FPS=45 for i=1,60 do fire("OnTick") end local c=R.load for i=1,240 do fire("OnTick") end local d=R.load FPS=55 for i=1,200 do fire("OnTick") end local e=R.load FPS=75 for i=1,200 do fire("OnTick") end ok("guard",a==1 and b==1 and c==1 and d<1 and e==d and R.load==1,a,b,c,d,e,R.load)
-- the limit removes only what is off the screen
seed(2) clear() run(.2) R.MOST_MARKS=200 for i=1,150 do R.Drops.fan("burst",R.tile(100+i%5,100,0),100+i%5,100+i%7,1,0) end Player.x=100 Player.y=100 fr(60) for i=1,150 do R.Drops.fan("burst",R.tile(300+i%5,300,0),300+i%5,300+i%7,1,0) end Player.x=100 Player.y=100 fr(5) for i=1,100 do R.Drops.fan("spray",R.tile(100+i%5,100,0),100+i%5,103+i%7,1,0) if i%5==0 then fr(1) end end local near,far=0,0 R.Store.each(false,function(m) if m.x<200 then near=near+1 else far=far+1 end end) ok("limit",near>=200 and far<60,"on the screen",near,"far away",far)
