-- big puddle and trails over the corner of four chunks (104,104), fresh and half dry
local R=RealisticBlood setTick(1/60) seed(3) clear() World.defaultMat=MATW or "Ceramic" run(.2) Player.x=104 Player.y=104
for d=0,7 do local a=d*math.pi/4 R.Pools.restore({x=104+math.cos(a)*(d%2)*.9,y=104+math.sin(a)*(d%2)*.9,z=0,kind="pool",shape=d,flip=1,dx=math.cos(a),dy=math.sin(a),scale=.95,born=R.now-20-(d%4)*60,grow=4,dry=400,wash=0,dryAt=0,mat=R.tile(104,104,0).mat}) end
for d=0,11 do R.Drops.fan(d%2==0 and "burst" or "spray",R.tile(104,104,0),104+d*.3-1.6,104+(d%3)-1,math.cos(d),math.sin(d),R.now) end
for i=1,120 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end
local function dump(name) openOut(name) for pass=1,2 do R.Store.each(pass==2,function(m) if m.hung then local t=R.TURNED[m.turned] local i=(((m.size-1)*t.shapes+m.shape)*t.dirs+m.dir)*7 local mx,my=m.midX or m.x,m.midY or m.y local L,T=floor((mx-my)*64+.5)+t.at[i+6],floor((mx+my)*32+.5)+t.at[i+7]
 for _,p in ipairs(m.hung) do emit("C",m.turned,m.shape,p.layer,p.frame,p.alpha,t.at[i+1],t.at[i+2]+p.frame*(t.at[i+4]+1),t.at[i+3],t.at[i+4],t.at[i+5],L,T,p.texture.r[1],p.texture.r[2],p.texture.r[3],p.texture.r[4],p.at.cell.x,p.at.cell.y,p.inst.sx,p.inst.sy) end end end) end openOut("/dev/null") end
floor=math.floor dump("shots/seam1.txt") snap("shots/seam_a.txt") setTick(.5) for i=1,300 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end dump("shots/seam2.txt") snap("shots/seam_b.txt") print("live",#R.Store.live(),"pieces",R.Floor.count)
