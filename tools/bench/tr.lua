-- Runs on walls: they creep down to the floor, become a part of the wall, and go and come back with it.
local R=RealisticBlood setTick(1/60) local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local function frame() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end local function fr(n) for i=1,n do frame() end end
local function wall(axis,z) for i=94,107 do World.walls[(axis==1 and "W98,"..i or "N"..i..",98")..","..(z or 0)]=true end end
-- the end of a flight at a wall: (u along it, height)
local function at(axis,u,h,z) z=z or 0 local probe=R.Path.newEnd() local x,y=axis==1 and 98.6 or u,axis==1 and u or 98.6 R.Path.trace(probe,R.tile(math.floor(x),math.floor(y),z),x,y,z+h+R.Path.FALL*0.01,axis==1 and -6 or 0,axis==1 and 0 or -6,0,nil,true) assert(probe.what=="face" or World.anyEnd,"no wall: "..probe.what) return probe end
local function runs(kind) local t={} R.Store.each(false,function(m) if m.kind==(kind or "trail") or not kind and m.kind=="run" then t[#t+1]=m end end) return t end
local Q={} local real=Renderer.renderPoly Renderer.renderPoly=function(s,t,x1,y1,x2,y2,x3,y3,x4,y4,...) Q[#Q+1]={t.path,x1+CAMX,y1+CAMY,x3+CAMX,y3+CAMY,...} return real(s,t,x1,y1,x2,y2,x3,y3,x4,y4,...) end
local function count(what) Q={} fire("RenderOpaqueObjectsInWorld",0,1,1,0) local n=0 for _,q in ipairs(Q) do if string.find(q[1],what) then n=n+1 end end return n end
local function start(axis,z) clear() if z then World.upper=true end wall(axis,z) run(.2) Player.x=100.5 Player.y=100.5 Player.z=z or 0 end

-- 1. every long run gets to the floor and every short one to its end above it, smoothly, faster at first, each in its own time
local all,short,jump,slower,times,feet,long=0,0,0,0,{},0,0
for axis=1,2 do for sd=1,5 do seed(sd) start(axis) for i=0,5 do R.Faces.splash(at(axis,95.5+i*2,.35+.1*(i%5)),.5) end fr(1)
 local was={} for t=1,60*48 do frame() for _,m in ipairs(runs()) do local w=was[m] or {len=0,t=0} was[m]=w if m.run and m.len>0 and not w.t0 then w.t0=t end local step=m.len-w.len if step<0 or step*192>1.2 then jump=jump+1 end w.len=m.len
   local whole=m.z-m.bottom if not w.third and m.len>whole/3 then w.third=t-(w.t0 or t) end if not w.two and m.len>whole*2/3 then w.two=t-(w.t0 or t) end if not m.run and not w.done then w.done=t-(w.t0 or t) end end if t%120==0 and #runs()>0 then local any=false for _,m in ipairs(runs()) do any=any or m.run end if not any then break end end end
 for m,w in pairs(was) do all=all+1 if not R.Faces.isShort(m) then long=long+1 end if m.run or math.abs(m.len-(m.z-m.bottom))>1e-6 or (m.bottom~=0)~=R.Faces.isShort(m) or m.bottom<0 then short=short+1 end if w.done and w.done-w.two>w.third then slower=slower+1 end times[#times+1]=(w.done or 0)/60 end
 R.Store.each(false,function(m) if not m.axis then feet=feet+1 end end) end end
table.sort(times) ok("long ones get to the floor, short ones stop above it",all>80 and long>15 and short==0,"runs",all,"long",long,"wrong",short) ok("no jumps",jump==0,jump) ok("the first third is faster than the last",slower==all,slower) ok("each has its own time",times[#times]/times[1]>1.8,string.format("%.0f to %.0f s, middle %.0f",times[1],times[#times],times[math.floor(#times/2)])) ok("a drop at the foot of the wall",feet>=long*.9 and feet<=long,feet,long)

