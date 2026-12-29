-- Puddles of every size become a part of the floor when they have stopped growing, and look the same there. Pictures pz_<n>_live and pz_<n>_floor, compared by pz.py.
local R=RealisticBlood
RealisticBlood.growSpeed=function() return 15 end setTick(1/20)
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local size=1
R.poolSize=function() return size end
local function frame() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end
local function calls() Draws=0 fire("RenderOpaqueObjectsInWorld",0,1,1,0) return Draws end
local takes=R.Floor.takes
local shot=0
for _,m in ipairs({"Ceramic","Grass","Carpet"}) do for _,sz in ipairs({.6,1,1.5,2,2.8}) do
  size=sz
  local here,hung,cuts,before,after,bad=0,0,0,0,0,0
  for sd=1,3 do
    seed(sd*7) clear() World.defaultMat=m run(.2) Player.x=100 Player.y=100
    for i=0,3 do R.Pools.start(nil,98+i%2*3.6,98+math.floor(i/2)*3.6,0,{.8,1.03},.1) end
    run(1.2)
    -- one is cut short while it grows, one gets less than a whole body
    local l=ALL("p")
    if l[1] then R.Pools.cut(l[1]) end
    if l[2] then R.Pools.limit(l[2],l[2].area*.5) end
    for i=1,20 do frame() end
    before=before+calls()
    for i=1,300 do frame() end
    after=after+calls()
    for _,p in ipairs(ALL("p")) do here=here+1 if p.hung and #p.hung>0 then hung=hung+1 end if p.full then cuts=cuts+1 end
      if p.scale<sz*.55 or p.scale>sz*1.45 then bad=bad+1 end end
  end
  ok(string.format("%s, size %.1f",m,sz),here>6 and hung==here and after==0 and bad==0,string.format("%d puddles, %d cut short, part of the floor %d | calls while they grow %d, at rest %d",here,cuts,hung,before,after))
end end
-- the same puddle drawn by the mod and as a part of the floor
for _,c in ipairs({{"Ceramic",1,nil},{"Ceramic",2,nil},{"Grass",2,nil},{"Ceramic",2,6},{"Carpet",1.5,10},{"Ceramic",1,6}}) do shot=shot+1
  for _,way in ipairs({"live","floor"}) do
    R.Floor.takes=way=="live" and function() return false end or takes
    size=c[2] seed(5) clear() World.defaultMat=c[1] run(.2) Player.x=100 Player.y=100
    local p=R.Pools.start(nil,100.2,100.3,0,{1,1},.1)
    if c[3] then R.Pools.limit(p,p.area*(c[3]==6 and .4 or .7)) end
    for i=1,170 do frame() end
    if p.full~=c[3] then print("FAIL cut at",p.full,c[3]) end
    R.Store.each(false,function(k) R.Store.remove(k) end) for i=1,30 do frame() end
    snap("shots/pz_"..shot.."_"..way..".txt")
  end
end
-- a save: cut and large puddles come back the same
R.Floor.takes=takes size=2 seed(9) clear() run(.2) Player.x=100 Player.y=100
for i=0,3 do R.Pools.start(nil,98+i%2*4,98+math.floor(i/2)*4,0,{.8,1.03},.1) end run(1.5) R.Pools.cut(ALL("p")[1]) run(14)
local function list() local t={} for _,p in ipairs(ALL("p")) do t[#t+1]=p.turned.." "..p.shape.." "..p.size.." "..p.zoom.." "..p.dir.." "..math.floor(p.midX*64+.5).." "..math.floor(p.midY*64+.5) end return t end
local a=list() fire("OnSave") fire("OnGameStart") for i=1,60 do frame() end local b=list() local same=#a==#b for i=1,#a do same=same and a[i]==b[i] end
ok("saved and loaded",same and #a>=3 and calls()==0,#a,a[1],b[1])
