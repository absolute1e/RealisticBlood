-- Runs on walls: they become a part of the wall, and go and come back with it.
local R=RealisticBlood setTick(1/60) local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local function frame() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end local function fr(n) for i=1,n do frame() end end
local function wall(axis,z) for i=94,107 do World.walls[(axis==1 and "W98,"..i or "N"..i..",98")..","..(z or 0)]=true end end
-- the end of a flight at a wall: (u along it, height)
local function at(axis,u,h,z) z=z or 0 local probe=R.Path.newEnd() local x,y=axis==1 and 98.6 or u,axis==1 and u or 98.6 R.Path.trace(probe,R.tile(math.floor(x),math.floor(y),z),x,y,z+h+R.Path.FALL*0.01,axis==1 and -6 or 0,axis==1 and 0 or -6,0,nil,true) assert(probe.what=="face" or World.anyEnd,"no wall: "..probe.what) return probe end
local function runs(kind) local t={} R.Store.each(false,function(m) if m.kind==(kind or "trail") then t[#t+1]=m end end) return t end
local Q={} local real=Renderer.renderPoly Renderer.renderPoly=function(s,t,x1,y1,x2,y2,x3,y3,x4,y4,...) Q[#Q+1]={t.path,x1+CAMX,y1+CAMY,x3+CAMX,y3+CAMY,...} return real(s,t,x1,y1,x2,y2,x3,y3,x4,y4,...) end
local function count(what) Q={} fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") local n=0 for _,q in ipairs(Q) do if string.find(q[1],what) then n=n+1 end end return n end
local function start(axis,z) clear() if z then World.upper=true end wall(axis,z) run(.2) Player.x=100.5 Player.y=100.5 Player.z=z or 0 end

-- 5. an empty window: no blood in the hole, over it the run ends at the frame; glass that breaks takes its blood along; a door that opens too
World.upper=nil Player.z=0 World.anyEnd=true local inside,seen=0,0 for sd=1,30 do seed(sd) clear() for x=94,107 do if x%2==0 then edge("N",x,98,"frame") else wallN(x,98) end end run(.2) Player.x=100.5 Player.y=100.5 for i=0,9 do local h=at(2,95.05+i*1.03,.1+.085*i) if h.what=="face" then R.Faces.splash(h,.5) R.Faces.drop(h,1,.2) end end fr(sd%4==0 and 60*30 or 200) Q={} fire("RenderOpaqueObjectsInWorld",0,1,1,0)
 for _,m in ipairs(runs()) do seen=seen+1 local u=m.x-math.floor(m.x) if math.floor(m.x)%2==0 and u>.18 and u<.82 then local z=m.z-m.len if (m.z<.8 and m.z>.3) or (m.z>=.8 and z<.8) then inside=inside+1 end end end
 for _,q in ipairs(Q) do if string.find(q[1],"RB_wall") then local mx,my=(q[2]+q[4])/2,(q[3]+q[5])/2 local x=98.03+mx/64 local z=((x+98.03)*32-my)/192 local u=x-math.floor(x) if math.floor(x)%2==0 and u>.2 and u<.8 and z>.32 and z<.78 then inside=inside+1 end end end end ok("window: nothing hangs in the hole",seen>40 and inside==0,"runs",seen,"in the hole",inside)

-- glass that breaks takes its blood along, and a door that is opened
World.anyEnd=nil World.upper=nil Player.z=0 for _,k in ipairs({{"glass","broken"},{"door","doorOpen"}}) do seed(3) clear() for x=94,107 do if x==100 then if k[1]=="glass" then edge("N",x,98,"frame") end edge("N",x,98,k[1]) else wallN(x,98) end end run(.2) Player.x=100.5 Player.y=100.5 for i=1,4 do R.Faces.splash(at(2,100.35+i*.06,.55),.4) end fr(150) local a=count("RB_wall")+count("RB_trail") World.edges["N100,98,0"][k[1]=="glass" and 2 or 1]=KINDS[k[2]] fr(20) local b=count("RB_wall")+count("RB_trail") World.edges["N100,98,0"][k[1]=="glass" and 2 or 1]=KINDS[k[1]] fr(20) local c=count("RB_wall")+count("RB_trail") ok(k[1].." with blood, then "..k[2],a>0 and b==0 and (c>0 or k[1]=="glass"),a,b,c) end

-- 6. save and load on the way
seed(4) start(2) for i=0,3 do R.Faces.splash(at(2,99.5+i,.75),.5) end fr(60*6) local before={} local moving=0 for _,m in ipairs(runs()) do before[#before+1]=m.len if m.run then moving=moving+1 end end fire("OnSave") local w=World.walls fire("OnGameStart") World.walls=w local worst,k=0,0 for i,m in ipairs(runs()) do k=k+1 worst=math.max(worst,math.abs(m.len-before[i])) end frame() for i,m in ipairs(runs()) do worst=math.max(worst,math.abs(m.len-before[i])) end fr(60*50) local left=0 for _,m in ipairs(runs()) do if m.run or m.len<m.z-m.bottom-.001 then left=left+1 end end ok("saved on the way: goes on where it was and gets down",moving>0 and k==#before and worst<.004 and left==0,moving,k,worst,left)
-- a run of 3.1.1 that was still on its way, and one that had ended half way
local d={} for i=0,1 do for _,v in ipairs({4,100+i,98,0,2,100.5+i,98.03,.6,0,.97,99,102,1,0,.028,.028,0,1,3+i,5,.01,150,-1,-1,0,.05,.2,1-i,33,0,0}) do d[#d+1]=v end end ModData.getOrCreate("RealisticBlood").faces=d ModData.getOrCreate("RealisticBlood").spots={} fire("OnGameStart") fr(60*50) local a,b=runs(),runs("run") ok("runs of an old save",#a==1 and not a[1].run and a[1].len==a[1].z and #b==1 and b[1].len==.2,#a,#b)
Renderer.renderPoly=real
