-- Large marks and drops on walls cost one image each where the wall is plain. When a part of the wall is cut away, or its tiles have different light, they fall into their parts again.
local R=RealisticBlood setTick(1/60)
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local Q,on={},false local real=Renderer.renderPoly
Renderer.renderPoly=function(s,t,x1,y1,x2,y2,x3,y3,x4,y4,r,...) if on then Q[#Q+1]={t.path,x1+CAMX,y1+CAMY,x2+CAMX,y2+CAMY,x3+CAMX,y3+CAMY,x4+CAMX,y4+CAMY,r} end return real(s,t,x1,y1,x2,y2,x3,y3,x4,y4,r,...) end
local function draw() Q={} on=true fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") on=false return Q end
local function fr(n) for i=1,n do fire("OnTick") if i%5==0 then fire("RenderOpaqueObjectsInWorld",0,1,1,0) end end end
local function area(q) local x={q[2],q[4],q[6],q[8]} local y={q[3],q[5],q[7],q[9]} local s=0 for i=1,4 do local k=i%4+1 s=s+x[i]*y[k]-x[k]*y[i] end return math.abs(s)/2 end
local function sum(l,k) local s,n=0,0 for _,q in ipairs(l) do if not k or string.find(q[1],k) then s=s+area(q) n=n+1 end end return s,n end
local function scene(axis) seed(5) clear() World.defaultMat="Concrete" for i=85,115 do if axis==2 then wallN(i,98) else wallW(98,i) end end run(.3) Player.x=axis==2 and 100.5 or 102.5 Player.y=axis==2 and 102.5 or 100.5
  for i=0,7 do local p=R.Path.newEnd() local u=96.95+i R.Path.trace(p,axis==2 and R.tile(math.floor(u),98,0) or R.tile(98,math.floor(u),0),axis==2 and u or 98.6,axis==2 and 98.6 or u,.62,axis==1 and -6 or 0,axis==2 and -6 or 0,0,nil,true) R.Faces.splash(p,.55) R.Faces.drop(p,1,0,-1.2) R.Faces.speck(p,.5,0,-.05) end fr(60*20) end
for axis=1,2 do scene(axis)
  local whole,n=sum(draw(),"RB_wall") ok("side "..axis..": a large mark over the joint of two tiles is one image",n==8,n) local all=#draw()
  -- the same place, tile by tile
  local pieces,parts=0,0 R.Store.each(false,function(m) if m.kind=="wall" then for _,p in ipairs(m.pieces) do parts=parts+1 pieces=pieces+area({"",p.x1,p.y1,p.x2,p.y2,p.x3,p.y3,p.x4,p.y4}) end end end)
  ok("side "..axis..": it covers the same as its parts",parts>n and math.abs(whole-pieces)<whole*.001,parts,whole,pieces)
  World.cut=function(x,y) return (axis==2 and x or y)<100 and (axis==2 and 1 or 2) or 0 end local cut,k=sum(draw(),"RB_wall") local wrong=0
  for _,q in ipairs(Q) do for i=2,8,2 do local X,Y=q[i]/64,q[i+1] local u=axis==2 and X+98.03 or 98.03-X if u<100-.06 and string.find(q[1],"RB_wall") then wrong=wrong+1 end end end
  ok("side "..axis..": a part of the wall is cut away: only that part goes",k>0 and cut>whole*.4 and cut<whole*.75 and wrong==0,k,cut/whole,wrong) World.cut=0
  local again,m=sum(draw(),"RB_wall") ok("side "..axis..": and comes back",m==n and math.abs(again-whole)<1e-6,m)
end
-- a lamp: every tile has another light
local info=getCell():getGridSquare(100,100,0):getLightInfo(0) local S=getmetatable(getCell():getGridSquare(100,100,0)).__index local keep=S.getLightInfo
S.getLightInfo=function(s) local v=.3+.1*((s.x+s.y)%6) return {getR=function() return v end,getG=function() return v end,getB=function() return v end} end fr(90) for i=1,3 do draw() end local _,lit=sum(draw(),"RB_wall")
ok("different light: tile by tile",lit>8,lit) S.getLightInfo=keep fr(120) for i=1,3 do draw() end local _,same=sum(draw(),"RB_wall") ok("the same light again: one image",same==8,same)
