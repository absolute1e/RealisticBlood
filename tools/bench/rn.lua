-- Runs on a wall: how many below a splash, how long, how fast, and that no two of them ever touch, even after ten shots at one place.
-- Lines "RUN scene look left upper-end length" are for lane.py, which looks at the pixels.
local R=RealisticBlood
setTick(1/60)
local F=R.Faces
local Drawn=0 local real=Renderer.renderPoly Renderer.renderPoly=function(s,t,...) if string.find(t.path or "","RB_run") or string.find(t.path or "","RB_tall") then Drawn=Drawn+1 end return real(s,t,...) end
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local function frame() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
local function each(kind) local t={} R.Store.each(false,function(m) if m.axis and m.kind==kind then t[#t+1]=m end end) return t end
local function runs() local t=each("trail") for _,m in ipairs(each("run")) do t[#t+1]=m end return t end
local function settle() for i=1,60 do fire("OnTick") end end
local function wall(sd) seed(sd) clear() World.defaultMat="Concrete" for i=94,107 do wallN(i,98) end run(.2) Player.x=100.5 Player.y=102.5 end
local function half(m) return F.isShort(m) and 1.6 or 3.3 end
-- pairs of runs that come nearer to each other than two pixels of wall
local function touching(l) local n,least=0,99 for i=1,#l do for k=i+1,#l do local a,b=l[i],l[k] if math.abs(a.x-b.x)+math.abs(a.y-b.y)<1.2 then
  local function span(m) return (m.x+m.y)*32-m.z*192,(m.z-m.bottom)*192 end local ta,ha=span(a) local tb,hb=span(b) local la,lb=(a.x-a.y)*64,(b.x-b.y)*64 if ta<tb+hb and tb<ta+ha then local gap=math.abs(la-lb)-half(a)-half(b) least=math.min(least,gap) if gap<2 then n=n+1 end end end end end return n,least end
local function tell(name,l) for _,m in ipairs(l) do if F.isShort(m) then local p=F.pieces(m)[1] print("RUN",name,"run",m.look,p.x1,p.y1,p.x2,p.y2,p.x3,p.y3) else for _,p in ipairs(F.pieces(m)) do print("RUN",name,"tall",m.look,p.x1,p.y1,p.x2,p.y2,p.x3,p.y3,p.v1,p.v3,m.z*1000+m.x) end end end end
-- single splashes of three sizes
local all,looks,lengths={},{},{}
for _,size in ipairs({.38,.52,.7}) do local s,l,none,ms,ml=0,0,0,0,0 for sd=1,40 do
  wall(sd) local probe=R.Path.newEnd() R.Path.trace(probe,R.tile(100,98,0),100.5,98.5,.5,0,-6,0,nil,true) F.splash(probe,size) settle()
  local a,b=0,0 for _,m in ipairs(runs()) do looks[m.kind..m.look]=true if F.isShort(m) then a=a+1 lengths[#lengths+1]=(m.z-m.bottom)*192 else b=b+1 end end
  s=s+a l=l+b ms=math.max(ms,a) ml=math.max(ml,b) if a+b==0 then none=none+1 end end
  all[#all+1]={s=s/40,l=l/40,none=none,ms=ms,ml=ml} print("splash",size,"short",s/40,"most",ms,"long",l/40,"most",ml,"without any",none.." of 40") end
ok("the more blood, the more runs",all[1].s<all[2].s and all[2].s<all[3].s and all[1].l<all[3].l) ok("most are short, no more than four and two",all[2].s>all[2].l*1.8 and all[3].s>all[3].l*1.8 and all[3].ms<=4 and all[3].ml<=2) ok("a small one may have none",all[1].none>0 and all[3].none==0,all[1].none)
table.sort(lengths) local n=0 for _ in pairs(looks) do n=n+1 end ok("of many kinds and lengths",n>=16 and lengths[1]<30 and lengths[#lengths]>55,n,string.format("%.0f to %.0f pixels, half below %.0f",lengths[1],lengths[#lengths],lengths[math.floor(#lengths/2)]))
-- ten shots at one place
local W=weapon("none",2,true,true)
local bad,least,number,shorts,still,calls=0,99,0,0,0,0
for sd=1,8 do wall(sd)
  local steps,last=0,{}
  for shot=1,10 do local z=newChr("IsoZombie",100.5,99.1,0) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) for i=1,(sd%2==0 and 9 or 1) do fire("OnWeaponHitCharacter",Player,z,sd%2==0 and W or weapon("none",2,true,false),1) end z.gone=true
    for i=1,75 do frame() if i%15==0 then local b,g=touching(runs()) bad=bad+b least=math.min(least,g) end end end
  for i=1,60*50 do fire("OnTick") if i%6==0 then fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end end
  local l=runs() local b,g=touching(l) bad=bad+b least=math.min(least,g) number=number+#l tell("ten"..sd,l)
  for _,m in ipairs(l) do if F.isShort(m) then shorts=shorts+1 elseif not m.run then still=still+1 end end
  Drawn=0 frame() calls=calls+Drawn
end
ok("ten shots at one place: no two runs touch",bad==0,"runs",number/8,"short",shorts/8,string.format("least wall between two: %.1f pixels",least)) ok("when they have stopped: a long one is three images at most, a short one one, two while it dries",still==number-shorts and calls>=number and calls<=2*shorts+3*still,still,shorts,calls)
-- not like a comb: of three neighbours the two gaps differ
local rows,even=0,0 for sd=1,40 do wall(sd) local probe=R.Path.newEnd() R.Path.trace(probe,R.tile(100,98,0),100.5,98.5,.5,0,-6,0,nil,true) F.splash(probe,.7) settle() local x={} for _,m in ipairs(runs()) do x[#x+1]=(m.x-m.y)*64 end table.sort(x) for i=3,#x do local a,b=x[i]-x[i-1],x[i-1]-x[i-2] if a<32 and b<32 then rows=rows+1 if math.max(a,b)<1.29*math.min(a,b) then even=even+1 end end end end
ok("no comb: gaps side by side differ",rows>10 and even<=rows*.12,even,rows)
-- how they move: never back, never in a jump, and slower at the end
local worst,back,slow,times,ended=0,0,0,{},0
for sd=1,4 do wall(sd) for i=0,3 do local probe=R.Path.newEnd() R.Path.trace(probe,R.tile(97+i*2,98,0),97.5+i*2,98.5,.5,0,-6,0,nil,true) F.splash(probe,.62) end
  local len,first,t0={},{},{} for i=1,60*45 do local before={} fire("OnTick") for _,m in ipairs(runs()) do local d=m.len-(len[m] or 0) if d<-1e-6 and m.tile.z==0 then back=back+1 end worst=math.max(worst,d*192)
    if m.len>0 and m.run then t0[m]=(t0[m] or 0)+1/60 if m.way<.2 then first[m]=m.len/m.way end end if F.isShort(m) and not m.run and len[m] and d>0 then ended=ended+1 if d<(first[m] or 0)/60/t0[m]*.6 then slow=slow+1 end end len[m]=m.len end end
  for _,t in pairs(t0) do times[#times+1]=t end end
table.sort(times) ok("they creep, they do not jump",back==0 and worst<1.2,string.format("most in a frame %.2f pixels",worst)) ok("a short one comes to a halt",ended>5 and slow>=ended*.9,slow,ended) ok("each at its own speed",times[#times]/times[1]>3,string.format("%.0f to %.0f s",times[1],times[#times]))
-- single drops
local stay,little,down,cuts=0,0,0,0
for sd=1,40 do wall(sd) for i=0,5 do local probe=R.Path.newEnd() R.Path.trace(probe,R.tile(95+i*2,98,0),95.5+i*2,98.5,.4+.05*i,0,-6,0,nil,true) local c0=#runs() F.drop(probe,1,.03,-1.2+.1*i) settle() local l=runs() if #l==c0 then stay=stay+1 elseif F.isShort(l[#l]) then little=little+1 else down=down+1 end end end
ok("a drop with a tail: many stay, some run a little, few come to the floor",stay>little and little>down*2 and down>0,stay,little,down)
-- a run goes through a drop: the drop is left out where the run is
local n,over=0,0
for sd=1,12 do
  wall(sd) local probe=R.Path.newEnd() R.Path.trace(probe,R.tile(100,98,0),100.5,98.5,.3,0,-6,0,nil,true) F.drop(probe,1,0,-.4) for i=1,5 do frame() end local s=each("spot")[1]
  R.Path.trace(probe,R.tile(100,98,0),100.5,98.5,.6,0,-6,0,nil,true) local got=nil
  for i=1,60 do F.splash(probe,.7) settle() for _,m in ipairs(each("trail")) do if math.abs(m.x-s.x)<.1 then got=m end end if got then break end for _,m in ipairs(runs()) do R.Store.remove(m) end end
  if got then n=n+1 for i=1,60*45 do fire("OnTick") end local sx=(got.x-got.y)*64
    for _,p in ipairs(s.pieces) do if math.min(p.x1,p.x2,p.x3,p.x4)<sx-.1 and math.max(p.x1,p.x2,p.x3,p.x4)>sx+.1 then over=over+1 end end end
end
ok("a run through a drop: one layer, not two",n>=10 and over==0,n,"two layers",over)
