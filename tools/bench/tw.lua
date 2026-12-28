-- Runs on walls: they become a part of the wall, and go and come back with it.
local R=RealisticBlood setTick(1/60) local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local function frame() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end local function fr(n) for i=1,n do frame() end end
local function wall(axis,z) for i=94,107 do World.walls[(axis==1 and "W98,"..i or "N"..i..",98")..","..(z or 0)]=true end end
-- the end of a flight at a wall: (u along it, height)
local function at(axis,u,h,z) z=z or 0 local probe=R.Path.newEnd() local x,y=axis==1 and 98.6 or u,axis==1 and u or 98.6 R.Path.trace(probe,R.tile(math.floor(x),math.floor(y),z),x,y,z+h+R.Path.FALL*0.01,axis==1 and -6 or 0,axis==1 and 0 or -6,0,nil,true) assert(probe.what=="face" or World.anyEnd,"no wall: "..probe.what) return probe end
local function runs(kind) local t={} R.Store.each(false,function(m) if m.kind==(kind or "trail") then t[#t+1]=m end end) return t end
local Q={} local real=Renderer.renderPoly Renderer.renderPoly=function(s,t,x1,y1,x2,y2,x3,y3,x4,y4,...) Q[#Q+1]={t.path,x1+CAMX,y1+CAMY,x3+CAMX,y3+CAMY,...} return real(s,t,x1,y1,x2,y2,x3,y3,x4,y4,...) end
local function count(what) Q={} fire("RenderOpaqueObjectsInWorld",0,1,1,0) local n=0 for _,q in ipairs(Q) do if string.find(q[1],what) then n=n+1 end end return n end
local function start(axis,z) clear() if z then World.upper=true end wall(axis,z) run(.2) Player.x=100.5 Player.y=100.5 Player.z=z or 0 end

-- 2. what is drawn last by the mod is exactly what then hangs on the wall, and it costs nothing any more
for axis=1,2 do seed(3) start(axis) R.Faces.splash(at(axis,100.4,.7),.5) while #runs()==0 do R.Faces.splash(at(axis,100.4,.7),.5) end local m=runs()[1] fr(3) local a=count("trail") local function flowing() for _,q in ipairs(runs()) do if q.run then return true end end return false end while flowing() do fire("OnTick") if flowing() then fire("RenderOpaqueObjectsInWorld",0,1,1,0) end end
 local l,t,h=R.Faces.place(m) fr(4) local sq=getCell():getGridSquare(m.tile.x,m.tile.y,0) local o=sq:getWall(axis==2) local p=m.hung and m.hung[1].inst local q=p and p.spr.tex local px,py=q and (sq.x-sq.y)*64-64+q.ox,q and (sq.x+sq.y)*32-192+q.oy
 ok("part of the wall, side "..axis,p and #o.at>=1 and count("trail")==0,"images on its way",a,"after",count("trail")) ok("at the same place",q and px==l and py==t and q.r[3]==11 and q.r[4]==h and q.r[2]==0,px,l,py,t,h) ok("its own side of a corner",p.spr:getProperties():has(axis==1 and "attachedW" or "attachedN")) 
 setTick(1) fr(700) ok("it dries on the wall",#m.hung==1 and m.hung[1].inst.spr.tex.r[1]==m.look*72+60,#o.at) setTick(1/60) end

-- 3. the wall is cut away and comes back: in the same frame, and nothing is lost
seed(7) start(2) for i=0,11 do R.Faces.splash(at(2,99.3+i*.25,.6),.5) end fr(60*4) local n0,c0=#runs(),count("RB_") World.cut=1 local c1=count("RB_") local v=0 fr(200) local c2=count("RB_") World.cut=0 local c3=count("RB_") local on=0 for _,m in ipairs(runs()) do if m.run then on=on+1 end end
ok("cut: gone in the same frame",c0>5 and c1==0 and c2==0,c0,c1,c2) ok("back: there in the same frame",#runs()==n0 and c3>=4,n0,#runs(),c3) World.cut=2 ok("the other side is cut: blood stays",count("RB_")==c3) World.cut=function(x,y) return x<101 and 1 or 0 end local c4=count("RB_") ok("a part of the wall is cut",c4>0 and c4<c3,c4,c3) World.cut=0
-- the game cuts walls only on the level of the player
World.cut=1 Player.z=1 ok("player one floor up: the wall is not cut there",count("RB_")==c3,count("RB_"),c3) Player.z=0 World.cut=0

-- 4. second floor: from inside down to the floor there, from outside past the edge down to the ground
seed(2) start(2,1) wall(2) for i=1,5 do R.Faces.splash(at(2,99.5+i*.4,.6,1),.5) end fr(60*50) local bad=0 for _,m in ipairs(runs()) do if m.run or m.tile.z~=1 or m.bottom~=1 then bad=bad+1 end end ok("second floor: down to its floor",#runs()>0 and bad==0,#runs(),bad)
seed(2) clear() wall(2,1) wall(2) World.upper=true for x=90,110 do for y=98,110 do World.holes[x..","..y..",1"]=true end end run(.2) Player.x=100.5 Player.y=100.5 for i=1,5 do R.Faces.splash(at(2,99.5+i*.4,.6,1),.5) end fr(60*90) local up,down=0,0 for _,m in ipairs(runs()) do if not m.run then if m.tile.z==1 then up=up+1 else down=down+1 end end end ok("outside: past the edge down to the ground",up>0 and up==down,up,down)

Renderer.renderPoly=real
