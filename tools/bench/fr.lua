-- What the first shot of a game costs on a machine that has never run this code, and later ones at new places, frame by frame and function by function.
local R=RealisticBlood
setTick(1/60)
-- the real clock: the mod looks at it
function getTimestampMs() return math.floor(nanos()/1e6) end
local W=weapon("none",2,true,true)
local spent,depth,calls={}, {}, {}
local function watch(t,name,label) local f=t[name] if type(f)~="function" then return end label=label or name
  t[name]=function(...) local a=nanos() local r1,r2,r3,r4,r5=f(...) spent[label]=(spent[label] or 0)+(nanos()-a)/1e6 calls[label]=(calls[label] or 0)+1 return r1,r2,r3,r4,r5 end end
for _,p in ipairs({{R,"tile"},{R,"light"},{R,"wallLight"},{R,"edge"},{R,"edgeNow"},{R.Path,"trace"},{R.Path,"free"},{R.Body,"point"},{R.Effects,"hit"},{R.Effects,"update"},{R.Drops,"update","Drops.update"},{R.Drops,"fan"},{R.Faces,"splash"},{R.Faces,"drop"},{R.Faces,"update","Faces.update"},
  {R.Floor,"update","Floor.update"},{R.Render,"ground"},{R.Render,"air"},{R.Shapes,"onWall"},{R.Shapes,"onFloor"},{R.Wounds,"answerHits"},{R.Wounds,"onHit"},{R,"updateObjects"}}) do watch(p[1],p[2],p[3]) end
local function shot(x,y,report)
  Player.x=x Player.y=y+5 for i=1,90 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
  local z=newChr("IsoZombie",x,y,0) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z)
  local worst,top,sum={},0,0
  for f=1,60 do spent,calls={},{} local a=nanos()
    if f==1 then for i=1,9 do fire("OnWeaponHitCharacter",Player,z,W,1) end end
    local b=nanos() fire("OnTick") local c=nanos() fire("RenderOpaqueObjectsInWorld",0,1,1,0) local d=nanos() fire("OnPostRender") local e=nanos()
    local t=(e-a)/1e6 sum=sum+t if t>top then top=t worst={f=f,s=spent,c=calls,p={(b-a)/1e6,(c-b)/1e6,(d-c)/1e6,(e-d)/1e6}} end end
  z.gone=true
  if report then local l={} for k,v in pairs(worst.s) do if v>.15 then l[#l+1]={k,v,worst.c[k]} end end table.sort(l,function(p,q) return p[2]>q[2] end) local s="" for i=1,math.min(9,#l) do s=s..string.format(" %s %.1f(%d)",l[i][1],l[i][2],l[i][3]) end
    print(string.format("%s: worst frame %.1f ms, number %d: hit %.1f tick %.1f ground %.1f air %.1f | mean %.2f |%s",report,top,worst.f,worst.p[1],worst.p[2],worst.p[3],worst.p[4],sum/60,s)) end
end
-- In the game the Lua machine itself has been running for minutes when the first shot falls: other Lua first, tables, strings, functions and calls into Java, none of it of the mod
local function others(seconds) local ends=nanos()+seconds*1e9 local list,sum={},0 local function mix(a,b,...) local n=select("#",...) return a*.5+b/3+n end local q=getCell():getGridSquare(100,100,0)
 while nanos()<ends do for i=1,2000 do local k=i%50 list[k]={x=i,y=i*2,n="a"..k,f={i,k}} local o=list[(k*7)%50] or list[k] sum=mix(sum%1000,math.sin(i)+o.x,o.y,o.f[1],k) if o.n=="a7" and sum>3 or not o.y then sum=sum+math.floor(math.sqrt(math.abs(sum))) end for a,b in ipairs(o.f) do sum=sum+a*b%7 end if i%5==0 then local s=q:getObjects():size() sum=sum+s+q:getX() end end table.sort(list,function(a,b) return a.x<b.x end) end end others(6)
World.rehearse=true if R.Render.rehearsals then R.Render.rehearsals=320 end seed(3) clear() World.defaultMat="Wood" for i=80,400 do wallN(i,95) end run(.5)
local times=0 if R.Effects.rehearse then local f=R.Effects.rehearse R.Effects.rehearse=function(...) times=times+1 return f(...) end end Player.x=100 Player.y=102 for i=1,700 do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end print("rehearsed shots",times) others(5) shot(100,97,"the first shot of a game") for i=1,25 do shot(100+(i%4)*2,97) end
for i=1,5 do shot(150+i*30,97,"new place "..i) shot(150+i*30,97,"same place, second shot") end
