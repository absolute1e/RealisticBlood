-- checks from the task
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local function frame() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
setTick(1/30)
local P=RB.Pools
-- 4: nothing in the air one second after
local worst=0 local tot=0
for _,c in ipairs({{"none",1,true,false},{"none",2,true,true},{"long",2},{"axe",2},{"small",1},{"blunt",1.5}}) do for s=1,12 do
 seed(s) clear() run(0.2) Player.x=100 Player.y=100.5 local z=newChr("IsoZombie",98.6,100.5,s) table.insert(Actors,z) z.reaction=s%2==0 and "ShotHeadFwd" or "ShotBelly" Player.zr=s%2==0 and "HeadLeft" or "HeadRight"
 hit(Player,z,weapon(c[1],c[2],c[3],c[4])) local w=0
 for i=1,60 do frame() local up=0 for _,d in ipairs(RB.Drops.air()) do if d.age>=i/30-0.05 and i>30 then up=up+1 end end if i==32 then w=up end if i>=32 then tot=tot+up end end
 worst=math.max(worst,w) if #RB.Effects.puffs()+#RB.Effects.threads()>0 then print("FAIL effects stay") end end end
ok("4 nothing hangs after 1 s",worst<=1,"drops of the burst still up at 1.05 s, worst case:",worst)
-- 2: time of the wall mark
local late,early,nowall=0,9,0
for s=1,20 do seed(100+s) clear() run(0.2) for y=95,106 do wallW(97,y) end Player.x=101 Player.y=100.5 local z=newChr("IsoZombie",98.4,100.5,0) table.insert(Actors,z) z.reaction="ShotHeadFwd" local t0=RB.now hit(Player,z,weapon("none",1,true,false)) run(1.2)
 local b for _,m in ipairs(RB.Faces.marks()) do if m.kind=="wall" then b=m.born-t0 end end if b then late=math.max(late,b) early=math.min(early,b) else nowall=nowall+1 end end
ok("2 splash on the wall",early>=0.28 and late<=0.45 and nowall<=2,string.format("%.2f..%.2f s, without: %d of 20",early,late,nowall))
-- 5: the puddle comes after the fall, grows and stops
local g0,g1,sz=9,0,0
for s=1,20 do seed(200+s) clear() run(0.2) local z=newChr("IsoZombie",100.5,100.5,s) table.insert(Actors,z) z.reaction="ShotBelly" hit(Player,z,weapon("none",1,true,false)) z.dead=true fire("OnZombieDead",z) run(1) local before=#P.list() local t0=RB.now z.floor=true local b=newChr("body",z.x,z.y,z.angle) b.md=z.md z.gone=true table.insert(Actors,b) fire("OnDeadBodySpawn",b) run(0.05)
 local p=P.list()[1] if before>0 or not p then print("FAIL pool",before,p) else local a=p.born-t0 g0=math.min(g0,a) g1=math.max(g1,a+p.grow) if a<0.9 or a>2.6 or p.grow<2.9 or p.grow>6.2 then print("FAIL times",a,p.grow) end
 local n=p.area sz=math.max(sz,n) run(12) if p.area~=n then print("FAIL grows on") end end end
ok("5 pool starts/ends",true,string.format("from %.1f s, last stops at %.1f s, biggest area %.3f (limit %.3f)",g0,g1,sz,math.pi*0.35^2)) ok("5 area",sz<=math.pi*0.35^2)
-- 8: ten bodies, no two alike
seed(5) clear() run(.2) for i=0,9 do local z=newChr("IsoZombie",96+(i%5)*2,98+math.floor(i/5)*2,i) table.insert(Actors,z) z.reaction="ShotHeadFwd" hit(Player,z,weapon("none",1,true,false)) die(z,.2) end run(8)
local seen,dup={},0 for _,p in ipairs(P.list()) do local k=p.kind..p.shape..p.flip..math.floor(p.scale*20)..math.floor(p.dx*4)..math.floor(p.dy*4) if seen[k] then dup=dup+1 end seen[k]=true end ok("8 ten puddles",#P.list()==10 and dup==0,#P.list(),dup)
-- 3/7: drying with pause, fast forward and save
local p=P.list()[1] local s0=RB.stage and P.stage(p).frame for i=1,60 do fire("OnTickEvenPaused") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end ok("7 pause",math.abs(P.stage(p).frame-s0)<0.01,s0,P.stage(p).frame)
setTick(0.5) run(p.dry*0.5) local f1=P.stage(p).frame fire("OnSave") local shape,flip,scale=p.shape,p.flip,p.scale local ns,nf,np=#RB.Drops.spots(),#RB.Faces.marks(),#P.list()
fire("OnGameStart") local q=P.list()[1] ok("7 save",q and q.shape==shape and q.flip==flip and math.abs(q.scale-scale)<.002 and math.abs(P.stage(q).frame-f1)<.1 and #RB.Drops.spots()==ns and #RB.Faces.marks()==nf and #P.list()==np,f1,q and P.stage(q).frame,ns,#RB.Drops.spots())
run(800) local dry=0 for _,p in ipairs(P.list()) do if P.isDry(p) then dry=dry+1 end end local small=0 for _,s in ipairs(RB.Drops.spots()) do if s.fade then small=small+1 end end ok("3 after 13 min",dry==#P.list() and small==0,"dry pools",dry,"small marks left",small,"large",#RB.Drops.spots())
-- explosion
ModData.getOrCreate("RealisticBlood").format=0 seed(9) clear() setTick(1/30) run(.2) local zs={} for i=1,4 do zs[i]=newChr("IsoZombie",100+i*0.7,100.5,i) table.insert(Actors,zs[i]) end
fire("OnThrowableExplode",{getExplosionRange=function() return 5 end},getCell():getGridSquare(100,100,0)) for i=1,4 do zs[i].dead=true fire("OnZombieDead",zs[i]) end
ok("blast",#RB.Effects.puffs()>5 and #RB.Drops.air()>40,#RB.Effects.puffs(),#RB.Effects.threads(),#RB.Drops.air()) for i=1,40 do frame() end
-- water
ModData.getOrCreate("RealisticBlood").format=0 seed(3) clear() run(.2) for x=95,105 do for y=95,105 do World.water[x..","..y..",0"]=true World.solidObj=World.solidObj end end local z=newChr("IsoZombie",100.5,100.5,0) table.insert(Actors,z) z.reaction="ShotHeadFwd" hit(Player,z,weapon("none",1,true,false)) die(z) for i=1,60 do frame() end
local cl=0 for _,s in ipairs(RB.Drops.spots()) do if s.life then cl=cl+1 end end ok("water",cl>0 and #P.list()==0,"clouds",cl,"pools",#P.list(),"spots",#RB.Drops.spots()) run(9) ok("water clears",#RB.Drops.spots()==0,#RB.Drops.spots()) World.water={}
