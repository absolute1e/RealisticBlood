-- where blood starts and comes down, for poses, directions and distances
local R=RealisticBlood setTick(1/60) local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local W=weapon("none",2,true,true) local poses={{"stands",0},{"runs, leans ahead",.5},{"leans back",-.45},{"lies on back",0,true},{"lies on face",0,true,true}}
for _,p in ipairs(poses) do local worstW,worstM,early,under,n,side=0,0,9,0,0,0 local farthest=0
 for d=0,7 do for s=1,3 do seed(d*10+s) clear() run(.2) local a=d*math.pi/4 Player.x=100.5+math.cos(a)*2 Player.y=100.5+math.sin(a)*2
  local z=newChr("IsoZombie",100.5,100.5,a+(p[2]<0 and 0 or 0)) z.lean=p[2] z.floor=p[3] z.front=p[4] table.insert(Actors,z) z.reaction="ShotHeadFwd" local bx,by=z:bonePos(7)
  local got local h=R.Effects.hit R.Effects.hit=function(k,x,y,zz,dx,dy,...) got={x=x,y=y,z=zz,dx=dx,dy=dy} return h(k,x,y,zz,dx,dy,...) end
  for i=1,7 do fire("OnWeaponHitCharacter",Player,z,W,1) end fire("OnTick") R.Effects.hit=h for i=1,8 do R.Effects.update() end
  worstW=math.max(worstW,math.sqrt((got.x-bx)^2+(got.y-by)^2))
  for _,q in ipairs(R.Drops.air()) do if q.kind=="puff" or q.kind=="thread" then worstM=math.max(worstM,math.sqrt((q.x-bx)^2+(q.y-by)^2)) end end
  local dirx,diry=-math.cos(a),-math.sin(a)
  R.Store.each(false,function(m) if m.turned=="burst" or m.turned=="spray" then local cx,cy=100.5,100.5 if p[3] then cx,cy=got.x,got.y end local along=(m.x-cx)*dirx+(m.y-cy)*diry n=n+1 if along-.68<.25 then under=under+1 end if along<0 then side=side+1 end farthest=math.max(farthest,along+.7) early=math.min(early,m.born-R.now) end end)
 end end
 ok(p[1],worstW<.1 and worstM<.2 and side==0,string.format("wound off by %.2f, mist and threads by %.2f tiles; fan parts %d, starting at the feet %d, on the wrong side %d, reaches %.1f tiles, comes down after %.2f s",worstW,worstM,n,under,side,farthest,early)) end
-- bones refuse: falls back
seed(1) clear() run(.1) local z=newChr("IsoZombie",100,100.5,0) z.badBones=true table.insert(Actors,z) z.reaction="ShotHeadFwd" fire("OnWeaponHitCharacter",Player,z,W,1) fire("OnTick") ok("works without bones",#R.Drops.air()>5)
