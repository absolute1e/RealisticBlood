-- When blood gets to a wall: as long as it flies, in the frame and at the place where it touches it. Both sides, near and far.
local R=RealisticBlood
setTick(1/60)
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local W=weapon("none",2,true,true)
local function frame() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end
local firsts={}
local miss,arrived,spread,late=0,0,0,0
for k,d in ipairs({.3,.6,1,1.6,2.4}) do
  local sum,n,gap=0,0,0
  for sd=1,16 do
    local axis=sd%2+1
    seed(sd) clear() World.defaultMat="Concrete"
    for i=90,110 do if axis==1 then wallW(98,i) else wallN(i,98) end end
    run(.2)
    local x,y=axis==1 and 98+d or 100.5,axis==1 and 100.5 or 98+d
    Player.x=axis==1 and x+3 or x Player.y=axis==1 and y or y+3
    local z=newChr("IsoZombie",x,y,0) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z)
    -- drops: the mark is where the drop is
    local real=R.Faces.drop
    R.Faces.drop=function(h,...)
      for _,p in ipairs(R.Drops.air()) do if p.hit==h then
        arrived=arrived+1
        local t=R.now-p.born
        if t-h.t>1/60+1e-6 then late=late+1 end
        local px,py,pz=p.x+p.vx*h.t,p.y+p.vy*h.t,p.z+p.vz*h.t-R.Path.FALL*h.t*h.t
        if math.abs(px-h.x)+math.abs(py-h.y)+math.abs(pz-h.z)>.06 then miss=miss+1 end
      end end
      return real(h,...)
    end
    for i=1,9 do fire("OnWeaponHitCharacter",Player,z,W,1) end
    local first,last=nil,nil
    local marks,at0=0,R.now
    for f=1,80 do
      frame()
      local c=0
      R.Store.each(false,function(m) if m.axis and m.kind~="trail" and R.now>=m.born then c=c+1 end end)
      if c>marks then first=first or f/60 last=f/60 end
      marks=c
    end
    R.Faces.drop=real
    if first then n=n+1 sum=sum+first gap=gap+last-first end
  end
  firsts[k]=sum/math.max(1,n) spread=math.max(spread,gap/math.max(1,n))
  print(string.format("%.1f tiles from the wall: the first mark after %.2f s, the last %.2f s later (%d shots)",d,firsts[k],gap/math.max(1,n),n))
end
ok("near: at once",firsts[1]>=.03 and firsts[1]<=.1,firsts[1])
ok("further away: later",firsts[1]<firsts[2] and firsts[2]<firsts[3] and firsts[3]<firsts[4] and firsts[4]<firsts[5])
ok("not all in the same moment",spread>.08,spread)
ok("drops leave their mark where and when they touch it",arrived>50 and miss==0 and late==0,arrived,miss,late)
