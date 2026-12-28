-- Runs below a splash on a wall: one to three, not evenly spaced, each with a thickness and a time of its own. Shotgun at a wall, and single splashes.
local R=RealisticBlood
setTick(1/60)
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local function frame() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
local function runs() local t={} R.Store.each(false,function(m) if m.kind=="trail" then t[#t+1]=m end end) return t end
local count,most,none,near,all={},0,0,99,0
local gaps,looks,ratio={},{},{}
for sd=1,60 do
  seed(sd) clear() World.defaultMat="Concrete" for i=94,107 do wallN(i,98) end run(.2) Player.x=100.5 Player.y=102.5
  local probe=R.Path.newEnd() R.Path.trace(probe,R.tile(100,98,0),100.5,98.5,.5,0,-6,0,nil,true) R.Faces.splash(probe,.5)
  frame() local l=runs() count[#l]=(count[#l] or 0)+1 most=math.max(most,#l) if #l==0 then none=none+1 end
  for i=1,#l do all=all+1 looks[l[i].look]=true for k=i+1,#l do local d=math.abs(l[i].x-l[k].x) near=math.min(near,d) gaps[#gaps+1]=d end end
end
table.sort(gaps)
ok("one splash: one to three runs",none==0 and most<=3 and (count[1] or 0)>20 and (count[2] or 0)>10,"one",count[1],"two",count[2],"three",count[3])
ok("not side by side, not evenly",near>=.08 and gaps[#gaps]/gaps[1]>2,string.format("%.2f to %.2f tiles",near,gaps[#gaps]))
local n=0 for _ in pairs(looks) do n=n+1 end ok("of many kinds",n>=10,n)
-- whole shots: runs of one shot within a splash
local worst,shots,sum,times=0,0,0,{}
for sd=1,16 do
  seed(sd) clear() World.defaultMat="Concrete" for i=94,107 do wallN(i,98) end run(.2) Player.x=100.5 Player.y=102.5
  local z=newChr("IsoZombie",100.5,99.1,0) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) for i=1,9 do fire("OnWeaponHitCharacter",Player,z,weapon("none",2,true,true),1) end z.gone=true
  for i=1,150 do frame() end local l=runs() shots=shots+1 sum=sum+#l
  for i=1,#l do local c=0 for k=1,#l do if math.abs(l[k].x-l[i].x)<.45 then c=c+1 end end worst=math.max(worst,c) end
  if sd<=5 then local w=#l local t0={} for _,m in ipairs(l) do t0[m]=0 end for f=1,60*45 do fire("OnTick") for _,m in ipairs(l) do if m.run and m.len>0 then t0[m]=t0[m]+1/60 end end end for _,m in ipairs(l) do times[#times+1]=t0[m] end end
end
table.sort(times) ok("a shotgun at a wall: no comb",worst<=4,"most in a tile",worst,string.format("runs a shot %.1f",sum/shots)) ok("each at its own speed",times[#times]/times[1]>2,string.format("%.0f to %.0f s",times[1],times[#times]))
