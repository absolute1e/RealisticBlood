-- Runs on walls: they become a part of the wall, and go and come back with it.
local R=RealisticBlood setTick(1/60) local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local function frame() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end local function fr(n) for i=1,n do frame() end end
local function wall(axis,z) for i=94,107 do World.walls[(axis==1 and "W98,"..i or "N"..i..",98")..","..(z or 0)]=true end end
-- the end of a flight at a wall: (u along it, height)
local function at(axis,u,h,z) z=z or 0 local probe=R.Path.newEnd() local x,y=axis==1 and 98.6 or u,axis==1 and u or 98.6 R.Path.trace(probe,R.tile(math.floor(x),math.floor(y),z),x,y,z+h+R.Path.FALL*0.01,axis==1 and -6 or 0,axis==1 and 0 or -6,0,nil,true) assert(probe.what=="face" or World.anyEnd,"no wall: "..probe.what) return probe end
local function runs(kind) local t={} R.Store.each(false,function(m) if m.kind==(kind or "trail") or not kind and m.kind=="run" then t[#t+1]=m end end) return t end
local Q={} local real=Renderer.renderPoly Renderer.renderPoly=function(s,t,x1,y1,x2,y2,x3,y3,x4,y4,...) Q[#Q+1]={t.path,x1+CAMX,y1+CAMY,x3+CAMX,y3+CAMY,...} return real(s,t,x1,y1,x2,y2,x3,y3,x4,y4,...) end
local function count(what) Q={} fire("RenderOpaqueObjectsInWorld",0,1,1,0) local n=0 for _,q in ipairs(Q) do if string.find(q[1],what) then n=n+1 end end return n end
local function start(axis,z) clear() if z then World.upper=true end wall(axis,z) run(.2) Player.x=100.5 Player.y=100.5 Player.z=z or 0 end

-- 2. a long one is put together from the picture of test G without a joint, at the size it has there, and costs three images at most
local n,joint,off,most,least,big,move,foot=0,0,0,0,9,0,0,0
for axis=1,2 do for sd=1,6 do seed(sd) start(axis) for i=0,5 do R.Faces.splash(at(axis,95.5+i*2,.25+.1*i),.65) end local tops={}
 for f=1,60*50 do fire("OnTick") if f%15==0 then for _,m in ipairs(runs("trail")) do if m.len>.02 then local p=R.Faces.pieces(m) most=math.max(most,#p) local cy=(m.x+m.y)*32-m.z*192
   for i=1,#p do local h=p[i].y4-p[i].y1 local r=math.abs(p[i].v3-p[i].v1)*128 if i>1 and (math.abs(p[i].y1-p[i-1].y4)>1e-6 or p[i].v1~=p[i-1].v3) then joint=joint+1 end if r>2 and not m.run then least=math.min(least,h/r) big=math.max(big,h/r) end end
   if math.abs(p[#p].y4-p[1].y1-m.len*192)>.01 then off=off+1 end
   -- the upper part stands still once the turns are there
   if #p==3 then local s=(p[1].y4-p[1].y1)/((p[1].v3-p[1].v1)*128) if tops[m] and math.abs(tops[m]-s)>1e-6 then move=move+1 end tops[m]=s end end end end end
 for _,m in ipairs(runs("trail")) do n=n+1 local p=R.Faces.pieces(m) if p[#p].v3~=1 or math.abs(m.z-m.len)>1e-3 then foot=foot+1 end end end end
ok("long ones: no joints, one to three pieces",n>15 and joint==0 and off==0 and most==3,n,"joints",joint,"length wrong",off,"most",most) ok("at the size the short ones have",least>.17 and big<.75,string.format("%.2f to %.2f pixels for a row",least,big)) ok("the upper part stands still while it grows",move==0,move) ok("each ends in its drop at the foot of the wall",foot==0,foot)

-- a short one stays as it was in test G: one image, which does not change any more
seed(4) start(2) for i=1,9 do R.Faces.splash(at(2,95.5+i,.6),.6) end fr(60*50) local n=0 for _,m in ipairs(runs("run")) do if not m.run and not m.hung then n=n+1 end end local v=0 R.Store.each(false,function(m) v=v+m.chunk.version end) local a=count("RB_run") fr(60) local w=0 R.Store.each(false,function(m) w=w+m.chunk.version end)
ok("short ones: an image each, nothing is worked out any more",n>5 and n==#runs("run") and a>=n and a<=2*n,n,a,"lists made anew",w-v)

-- 3. the wall is cut away and comes back: in the same frame, and nothing is lost
seed(7) start(2) for i=0,11 do R.Faces.splash(at(2,99.3+i*.25,.6),.5) end fr(60*4) local n0,c0=#runs(),count("RB_") World.cut=1 local c1=count("RB_") local v=0 fr(200) local c2=count("RB_") World.cut=0 local c3=count("RB_") local on=0 for _,m in ipairs(runs()) do if m.run then on=on+1 end end
ok("cut: gone in the same frame",c0>5 and c1==0 and c2==0,c0,c1,c2) ok("back: there in the same frame",#runs()==n0 and c3>=4,n0,#runs(),c3) World.cut=2 ok("the other side is cut: blood stays",count("RB_")==c3) World.cut=function(x,y) return x<101 and 1 or 0 end local c4=count("RB_") ok("a part of the wall is cut",c4>0 and c4<c3,c4,c3) World.cut=0
-- the game cuts walls only on the level of the player
World.cut=1 Player.z=1 ok("player one floor up: the wall is not cut there",count("RB_")==c3,count("RB_"),c3) Player.z=0 World.cut=0

-- 4. second floor: from inside down to the floor there, from outside past the edge down to the ground
seed(2) start(2,1) wall(2) for i=1,5 do R.Faces.splash(at(2,99.5+i*.4,.6,1),.5) end fr(60*50) local bad=0 for _,m in ipairs(runs()) do if m.run or m.tile.z~=1 or (m.bottom~=1)~=R.Faces.isShort(m) or m.bottom<1 then bad=bad+1 end end ok("second floor: down to its floor",#runs()>0 and bad==0,#runs(),bad)
seed(2) clear() wall(2,1) wall(2) World.upper=true for x=90,110 do for y=98,110 do World.holes[x..","..y..",1"]=true end end run(.2) Player.x=100.5 Player.y=100.5 for i=1,9 do R.Faces.splash(at(2,95.5+i,.6,1),.6) end fr(60*90) local up,down=0,0 for _,m in ipairs(runs()) do if not m.run and not R.Faces.isShort(m) then if m.tile.z==1 then up=up+1 else down=down+1 end end end ok("outside: past the edge down to the ground",up>0 and up==down,up,down)

Renderer.renderPoly=real
