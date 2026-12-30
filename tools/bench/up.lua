-- An update of the mod in the middle of a game. First run with an older version: a fight, then the save is written to shots/up_save_VERSION.lua. Then with the new one, that file
-- given before this script: everything comes back where it was, nothing complains, and blood goes on. up.py does both.
local R=RealisticBlood setTick(1/60) local said={} local say=print
print=function(...) local s=table.concat({tostring((...))}," ") if string.find(s,"could not") or string.find(s,"rror") then said[#said+1]=s end say(...) end
local function ok(n,c,...) say((c and "ok   " or "FAIL ")..n,...) end
local function fr(n) for i=1,n do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end end
local function room() clear() World.defaultMat="Wood" for i=95,106 do wallN(i,98) wallW(95,i) end World.mat["103,103,0"]="Carpet" end
local function number(v) return string.format("%.3f",v or -1) end
local arms={weapon("none",2,true,true),weapon("none",1,true,false),weapon("Blunt",1.5,false),weapon("long",1.5,false)}
local function fight(n,from) for k=1,n do local z=newChr("IsoZombie",97+k%4*2.2,99.2+math.floor(k/4)%3*2,k) z.pose="stands" z.reaction=k%2==0 and "ShotHeadFwd" or "ShotChest" table.insert(Actors,z)
  Player.x=z.x+1.3 Player.y=z.y+1.6 local w=arms[(k+from)%4+1] for i=1,(k%4==0 and 9 or 2) do fire("OnWeaponHitCharacter",Player,z,w,1) end z.dead=true fire("OnZombieDead",z) fr(40) z.floor=true z.pose="back" fr(20)
  local b=newChr("body",z.x,z.y,z.angle) b.pose="back" b.md=z:getModData() z.gone=true table.insert(Actors,b) fire("OnDeadBodySpawn",b) fr(60) end end

if not SAVED then
  seed(77) room() run(.3) fight(14,0) fr(60*20) fight(1,3) fire("OnSave")
  local d=ModData.getOrCreate("RealisticBlood") openOut("shots/up_save_"..R.VERSION..".lua") emit("SAVED={from='"..R.VERSION.."',format="..d.format..",spots={},faces={},pools={}}")
  for _,n in ipairs({"spots","faces","pools"}) do local l=d[n] emit("do local l=SAVED."..n.." local function a(...) for _,v in ipairs({...}) do l[#l+1]=v end end")
    for i=1,#l,40 do local t={} for k=i,math.min(#l,i+39) do t[#t+1]=string.format("%.4f",l[k]) end emit("a("..table.concat(t,",")..")") end emit("end") end openOut("/dev/null")
  say("written by",R.VERSION,"format",d.format,"numbers",#d.spots,#d.faces,#d.pools) return
end

local d=ModData.getOrCreate("RealisticBlood") for k,v in pairs(SAVED) do if k~="from" then d[k]=v end end
local n1,n2,n3=#SAVED.spots/20,#SAVED.faces/31,#SAVED.pools/15
seed(78) room() for k in pairs(d) do d[k]=nil end for k,v in pairs(SAVED) do if k~="from" then d[k]=v end end
fire("OnGameStart") fr(1)
local f,w,p=0,0,#ALL("p") R.Store.each(false,function(m) if m.axis then w=w+1 else f=f+1 end end)
ok("a save of "..SAVED.from.." opens in "..R.VERSION..": every mark on the floor, on walls, every puddle",n1==f and n2==w and n3==p and n1>100 and n2>20 and n3>5,"floor",n1,f,"walls",n2,w,"puddles",n3,p)
-- each where it was
local floorAt,wallAt={},{} R.Store.each(false,function(m) local l=m.axis and wallAt or floorAt l[#l+1]=m end) local far=0
local function near(l,x,y,z) local best=9 for _,m in ipairs(l) do best=math.min(best,math.max(math.abs(m.x-x),math.max(math.abs(m.y-y),z and math.abs(m.z-z) or 0))) end far=math.max(far,best) end
for i=1,#SAVED.spots,20 do near(floorAt,SAVED.spots[i+1],SAVED.spots[i+2]) end for i=1,#SAVED.faces,31 do near(wallAt,SAVED.faces[i+5],SAVED.faces[i+6],SAVED.faces[i+7]) end
ok("each lies where it was, to a pixel (1/64 of a tile)",far<=1/64,string.format("at most %.4f",far))
local moved=0 local pat={} for _,q in ipairs(ALL("p")) do pat[number(q.x).." "..number(q.y).." "..number(q.scale).." "..q.shape.." "..q.kind]=true end local PK={"pool","rag","soft"}
for i=1,#SAVED.pools,15 do local s=SAVED.pools if not pat[number(s[i]).." "..number(s[i+1]).." "..number(s[i+8]).." "..s[i+4].." "..PK[s[i+3]]] then moved=moved+1 end end
ok("puddles keep place, shape and size",moved==0,moved)
fr(60*8) ok("they become a part of the floor",R.Floor.count>0,R.Floor.count)
-- the game goes on: more blood, and a second save by the new version
local before=R.Store.made or 0 fight(8,1) ok("new blood beside the old",(R.Store.made or 0)>before+20,(R.Store.made or 0)-before) fr(60*12)
local a,b,c=0,0,#ALL("p") R.Store.each(false,function(m) if m.axis then b=b+1 else a=a+1 end end) fire("OnSave") local e=ModData.getOrCreate("RealisticBlood")
local s1,s2,s3=#e.spots/20,#e.faces/31,#e.pools/15 fire("OnGameStart") fr(1) local a2,b2,c2=0,0,#ALL("p") R.Store.each(false,function(m) if m.axis then b2=b2+1 else a2=a2+1 end end)
ok("saved again and opened again",a2==s1 and b2==s2 and c2==s3 and c2>=n3,a.."/"..a2,b.."/"..b2,c.."/"..c2)
fr(60*5) ok("nobody complained",#said==0,said[1])
