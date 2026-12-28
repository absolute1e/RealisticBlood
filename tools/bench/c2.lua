local R=RealisticBlood setTick(1/60) local function fr(n) for i=1,n do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end end
local lights={day={1,1,1},night={.22,.24,.34},lamp={.8,.7,.5}} local n=0
for _,m in ipairs({"Wood","Concrete","Ceramic","Carpet","Grass"}) do for ln,L in pairs(lights) do if ln=="day" or m=="Wood" or m=="Grass" then
 for _,what in ipairs({"pool","burst","drop","flesh","halfdry","dry"}) do seed(4) clear() LIGHT=L World.defaultMat=m run(2) Player.x=100.5 Player.y=100.5 local t=R.tile(100,100,0) local mat=t.mat
  if what=="burst" then R.Drops.fan("burst",t,100.5,100.5,1,0,R.now-1) elseif what=="drop" then for i=1,3 do R.Drops.mark(100.2+i*.25,100.4,0,1.2) end
  elseif what=="flesh" then R.Drops.restore("flesh",{tile=t,x=100.5,y=100.5,along=.1,dx=1,dy=0,look=1,born=R.now-1,appear=.1,dry=200,wash=0,dryAt=0}) else
   local kind=mat.look=="smooth" and "pool" or mat.look=="soft" and "soft" or "rag" local age=what=="pool" and 6 or what=="halfdry" and 230 or 900 R.Pools.restore({x=100.1,y=100.3,z=0,kind=kind,shape=2,flip=1,dx=1,dy=0,scale=.95,born=R.now-age,grow=4,dry=400,wash=0,dryAt=0,mat=mat}) end
  local nm="shots/c_"..m.."_"..ln.."_"..what local add=R.Floor.add R.Floor.add=function() end fr(20) for _,q in ipairs({"p","s"}) do for _,k in ipairs(ALL(q)) do if k.hung then print("already hung",what) end end end
  -- as it is drawn while it lives, whatever the queue has done
  local keep=R.Floor.add clear2=nil snap(nm.."_a.txt") R.Floor.add=add R.Store.each(what=="pool" or what=="halfdry" or what=="dry",function(m) add(m) end) fr(40) snap(nm.."_b.txt") if #R.Store.live()>0 then print("still live",m,what) end n=n+1 end end end end print("pairs",n)
