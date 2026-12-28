-- every pose, weapon and part of the body: is the wound on the body, and at the height of that part
local R=RealisticBlood setTick(1/60) local L=0.61237/1.5
local Ws={{"pistol",weapon("none",1,true,false)},{"shotgun",weapon("none",2,true,true)},{"bat",weapon("none",1.2,false)}}
local P={{"stands"},{"leans"},{"bowed"},{"back_leaning"},{"kneels",{knees=true}},{"sits",{sit=true}},{"crawls",{crawl=true}},{"falling",{ragdoll=true}},{"dropping",{ragdoll=true,floor=true}},{"dropping",{floor=true,knocked=true}},{"back",{floor=true}},{"front",{floor=true,front=true}}}
local parts={head={r="ShotHeadFwd",b={5,6,7}},chest={r="ShotChest",b={3,4,5}},legs={r="ShotLegL",b={20,21,22}},arm={r="ShotShoulderR",b={14,15}},belly={r="ShotBelly",b={2,3,4}}}
local function near(z,bones,x,y,h) local best=9 for i=1,#bones-1 do local ax,ay,az=z:bone3(bones[i]) local bx,by,bz=z:bone3(bones[i+1]) for k=0,10 do k=k/10 local d=math.sqrt((ax+(bx-ax)*k-x)^2+(ay+(by-ay)*k-y)^2+(az+(bz-az)*k-h)^2) if d<best then best=d end end end return best end
for round=1,2 do local bad,n=0,0 print(round==1 and 'lengths as assumed' or 'after lying bodies were seen')
for _,p in ipairs(P) do local line="" for _,pn in ipairs({"head","chest","belly","arm","legs"}) do local worst,off,asks,guess=0,0,0,0 for _,w in ipairs(Ws) do if w[1]~="bat" or pn=="head" or (p[2] and p[2].floor and (pn=="chest" or pn=="legs")) then for d=0,7 do for s=1,3 do seed(d*7+s) clear() run(.05)
 local z=newChr("IsoZombie",100.4,100.6,d*math.pi/4+.2) z.pose=p[1] z.size=SPREAD and .92+.08*s or SCALE or 1 for k,v in pairs(p[2] or {}) do z[k]=v end table.insert(Actors,z) Player.x=z.x+math.cos(d*1.3)*2 Player.y=z.y+math.sin(d*1.3)*2 Player.angle=math.atan2(z.y-Player.y,z.x-Player.x)
 z.reaction=parts[pn].r z.hitHead=pn=="head" and 1 or 0 z.hitLegs=pn=="legs" Player.aimFloor=z.floor
 local got local h=R.Effects.hit R.Effects.hit=function(k,x,y,zz,dx,dy,u0,u1,o) got={x=x,y=y,z=zz,o=o} end BoneAsks=0 fire("OnWeaponHitCharacter",Player,z,w[2],1) fire("OnTick") R.Effects.hit=h
 if got then n=n+1 local all={{6,7},{5,6},{4,5},{3,4},{2,3},{20,21,22},{24,25,26},{5,14,15},{5,8,9}} local e=near(z,parts[pn].b,got.x,got.y,got.z/L) local b=9 for _,c in ipairs(all) do b=math.min(b,near(z,c,got.x,got.y,got.z/L)) end if pn=="legs" then e=math.min(e,near(z,{24,25,26},got.x,got.y,got.z/L)) end worst=math.max(worst,e) off=math.max(off,b) asks=math.max(asks,BoneAsks) if not got.o.at.bone then guess=guess+1 end if b>.2 then bad=bad+1 end end end end end end
 line=line..string.format(" | %s %.2f %.2f",pn,worst,off)..(guess>0 and " guessed "..guess or "") if pn=="head" then line=line.." asks "..asks end end
 print((string.format("%-13s%s",p[1]..(p[2] and p[2].ragdoll and "+R" or ""),line))) end
print((bad==0 and "ok   " or "FAIL ").."wounds on the body: "..(n-bad).." of "..n.."   (numbers: tiles from the part that was hit, tiles from the nearest part of the body)")

end
