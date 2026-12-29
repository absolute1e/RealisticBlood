-- Blows with a bat, for two versions: how much blood lies on the floor (square tiles of paint) after a fight of so many blows, how it is spread, and what it costs.
local R=RealisticBlood setTick(1/60)
-- how much of its picture each kind of mark covers (mean of the shapes, from the sheets)
local FILL={burst=.121,spray=.067,splash=.170,speck=.074,drop=.249,streak=.123,dot=.389,tear=.118,dust=.069,blot=.206,line=.123}
local bat=weapon("Blunt",1.4,false)
-- whether a skull breaks is a matter of chance (0.2, a critical blow 0.6): here it is settled
local crush=false local chance=R.chance R.chance=function(p) if math.abs(p-.2)<1e-9 or math.abs(p-.6)<1e-9 then return crush end return chance(p) end
local calls=0 local real=Renderer.renderPoly Renderer.renderPoly=function(...) calls=calls+1 return real(...) end
local function frame(n) for i=1,n do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) end end
local function count() local paint,n,far,by,twins,list=0,0,0,{},0,{} R.Store.each(false,function(m) if m.axis then return end local a=4*m.along*m.across*(FILL[m.turned] or .1) paint=paint+a n=n+1 by[m.turned]=(by[m.turned] or 0)+1 list[#list+1]=m
  local d=math.sqrt((m.x-100.5)^2+(m.y-100.5)^2) if d>1.6 then far=far+1 end end)
  -- the same picture of the same size within half a tile
  for i=1,#list do for j=i+1,#list do local a,b=list[i],list[j] if a.turned==b.turned and a.look==b.look and a.size==b.size and (a.x-b.x)^2+(a.y-b.y)^2<.25 then twins=twins+1 end end end return paint,n,far,by,twins end
local total,fights=0,0
for _,c in ipairs({{"1 blow, lives",1,false},{"3 blows, the last kills",3,true},{"4 blows, the last kills",4,true},{"5 blows, the last kills",5,true},{"4 blows, the skull breaks",4,true,true}}) do
  local P,N,F,T,B,made,Q,ms,worst,each=0,0,0,0,{},0,0,0,0,{}
  for sd=1,40 do seed(sd*31) clear() World.defaultMat="Concrete" run(.2) local z=newChr("IsoZombie",100.5,100.5,sd) z.pose="stands" table.insert(Actors,z) Player.x=101.7 Player.y=100.5 local m0=R.Drops.made.bit local before=0
    crush=c[4]==true
    for b=1,c[2] do if c[4] and b==c[2] then Player.crit=true end local a=nanos()
      z.reaction="" fire("OnWeaponHitCharacter",Player,z,bat,1)
      if c[3] and b==c[2] then local pool=R.Pools.start R.Pools.start=function() end die(z,.05) frame(120) R.Pools.start=pool else frame(70) end
      ms=ms+(nanos()-a)/1e6 local p=count() each[b]=(each[b] or 0)+p-before before=p end
    Player.crit=false calls=0 frame(1) Q=Q+calls local p,n,f,by,t=count() P,N,F,T=P+p,N+n,F+f,T+t for k,v in pairs(by) do B[k]=(B[k] or 0)+v end made=made+R.Drops.made.bit-m0 end
  local s="" for _,k in ipairs({"line","dot","tear","dust","blot","drop","streak","speck","splash","burst","spray"}) do if B[k] then s=s..string.format(" %s %.1f",k,B[k]/40) end end local e="" for i=1,#each do e=e..string.format(" %.3f",each[i]/40) end
  print(string.format("%-27s paint %.3f (blow by blow%s) | marks %.1f, further than 1.6 tiles %.1f, twins %.2f | drops in the air %.0f | calls at rest %.1f |%s",c[1],P/40,e,N/40,F/40,T/40,made/40,Q/40,s))
  if c[3] and not c[4] then total,fights=total+P/40,fights+1 end end
print(string.format("mean of the fights: %.3f",total/fights))
-- the rules for the new blood (test M); older versions only say their numbers
if RealisticBlood.TURNED.line then local bad=0 local function ok(n,c,...) if not c then bad=bad+1 end print((c and "ok   " or "FAIL ")..n,...) end
  local function fight(n,sd,mat) seed(sd) clear() World.defaultMat=mat or "Concrete" run(.2) local z=newChr("IsoZombie",100.5,100.5,sd) z.pose="stands" table.insert(Actors,z) Player.x=101.7 Player.y=100.5 for b=1,n do z.reaction="" fire("OnWeaponHitCharacter",Player,z,bat,1) frame(70) end return z end
  local new={dot=true,tear=true,dust=true,blot=true,line=true} crush=false local small,all,old,near=0,0,0,0 for sd=1,30 do fight(3,sd*11) R.Store.each(false,function(m) all=all+1 if m.turned=="dot" or m.turned=="dust" then small=small+1 end if not new[m.turned] then old=old+1 end if (m.x-100.5)^2+(m.y-100.5)^2<2.25 then near=near+1 end end) end
  ok("small drops beside the lines",small>all*.2 and old==0,small,all,old) ok("most stay within a tile and a half of the body",near>all*.9,near,all)
  -- the lines: how many, how long, which way, how far; blow by blow, each alone
  local want,first={{2,4},{3,6},{3,6}},9 for n=1,3 do local count,long,point,dir,far,blots,few,twins,blows=0,0,0,0,0,0,0,0,40 for sd=1,blows do seed(sd*19+n) clear() World.defaultMat="Concrete" run(.2) local z=newChr("IsoZombie",100.5,100.5,sd) z.pose="stands" table.insert(Actors,z) Player.x=101.7 Player.y=100.5
      for b=1,n do z.reaction="" if b==n then local t={} R.Store.each(false,function(m) t[#t+1]=m end) for _,m in ipairs(t) do R.Store.remove(m) end end fire("OnWeaponHitCharacter",Player,z,bat,1) frame(70) end
      local l,sx,sy={},0,0 R.Store.each(false,function(m) if m.turned=="line" then l[#l+1]=m sx=sx+m.dx sy=sy+m.dy long=long+m.along if (m.x-100.5)^2+(m.y-100.5)^2>2.25 then far=far+1 end elseif m.turned=="blot" then blots=blots+1 end end)
      for i=1,#l do for j=i+1,#l do local a,b=l[i],l[j] if a.look==b.look and (a.x-b.x)^2+(a.y-b.y)^2<1 or a.size==b.size and a.dir==b.dir and (a.x-b.x)^2+(a.y-b.y)^2<.03 then twins=twins+1 end end end
      count=count+#l if #l<2 then few=few+1 end if #l>0 and sx<0 and math.abs(math.atan2(sy,-sx))<.7 then dir=dir+1 end end
    ok(string.format("blow %d: lines %.1f a blow, half length %.2f, further than 1.5 tiles %.0f %%",n,count/blows,long/count,100*far/count),count/blows>=want[n][1]*.85 and count/blows<=want[n][2] and far<count*.12) ok(string.format("blow %d: the way of the blow can be seen",n),dir>=blows*(n==1 and .85 or .95),dir,blows) ok(string.format("blow %d: no two alike side by side",n),twins<=blows*.03,twins) if n==1 then first=long/count else ok("longer lines than those of a first blow",long/count>first*1.12,first,long/count) end if n==1 then ok("no blot from a first blow",blots==0,blots) end end
  -- they are saved and come back as they were
  fight(4,5) local function list() local t={} R.Store.each(false,function(m) t[#t+1]=m.turned.." "..m.look.." "..m.size.." "..(m.dir or "").." "..string.format("%.2f %.2f",m.x,m.y) end) table.sort(t) return table.concat(t,"|"),#t end
  local a,n=list() fire("OnSave") fire("OnGameStart") run(.3) local b,k=list() ok("the same after saving and loading",n>8 and a==b,n,k) local d=ModData.getOrCreate("RealisticBlood") for q in pairs(d) do d[q]=nil end
  -- a pistol and an axe leave nothing of it
  local other=0 for _,w in ipairs({weapon("none",1,true,false),weapon("axe",2),weapon("none",2,true,true)}) do seed(9) clear() run(.2) local z=newChr("IsoZombie",100.5,100.5,1) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) Player.x=102 Player.y=100.5 for i=1,3 do fire("OnWeaponHitCharacter",Player,z,w,1) frame(60) end R.Store.each(false,function(m) if new[m.turned] then other=other+1 end end) end ok("other weapons as before",other==0,other)
  -- one that walks away leaves a short trail, and it ends
  local trail,late=0,0 for sd=1,12 do local z=fight(2,sd*7) for i=1,240 do z.x=z.x+.01 frame(1) end R.Store.each(false,function(m) if m.x>100.9 then trail=trail+1 end end) local n1=R.Store.count(false) frame(300) late=late+R.Store.count(false)-n1 end ok("a short trail, then it stops",trail>=12 and trail<=60 and late<=4,trail/12,late)
  for _,m in ipairs({"Grass","Sand","Wood","Tiles"}) do fight(4,8,m) end ok("other floors without errors",true) print(bad==0 and "ok   blunt weapons" or "FAIL "..bad.." of blunt weapons") end
