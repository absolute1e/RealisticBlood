-- A bloody wall at rest at the pace of a real game (a frame every 5 ms), and every frame of the mod that takes longer than 5 ms with its time since Java began, to be compared with
-- the log of Java: -Xlog:deoptimization=debug,jit+compilation=debug. From second 12 on some Lua of another kind comes in now and then, as from other mods.
local R=RealisticBlood
setTick(1/200)
seed(21) clear() World.defaultMat="Concrete" for i=85,115 do wallN(i,98) end run(.2) Player.x=100.5 Player.y=102.5
local function draw() fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
for k=1,15 do local gun=k%2==0 local z=newChr("IsoZombie",96.5+(k*37%70)/10,99.1,k) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z) Player.x=z.x
  for i=1,(gun and 9 or 1) do fire("OnWeaponHitCharacter",Player,z,weapon("none",gun and 2 or 1,true,gun),1) end z.gone=true for i=1,60 do fire("OnTick") if i%4==0 then draw() end end end
Player.x=100.5 Renderer.renderPoly=function() end
local kinds={
 function() local class={} class.__index=class local o=setmetatable({v=1},class) function class:add(k,...) local n=select("#",...) self.v=self.v+(k or 1)+n return self.v,n end for i=1,40 do o:add(i%3==0 and i or nil,i,"x") end end,
 function() local s="" for i=1,60 do s=s..i if #s>40 then s=string.sub(s,2,9) end end return string.format("%s %.2f",s,3.5) end,
 function() local t={} for i=1,50 do t[i]=(i*7)%13 end table.sort(t,function(a,b) return a>b end) local n=0 for k,v in pairs(t) do n=n+(v and 1 or 0) end return n end,
 function() for i=1,20 do pcall(function(a) if a%7==0 then error("x") end return a^2 end,i) end end,
 function() local f=function(x) if x<2 then return x end return x end local c=coroutine and 1 or 0 for i=30,1,-3 do c=c+f(i)%4 end repeat c=c/2 until c<1 return -c end,
}
local first=uptime() local slow,sum,n,worst=0,0,0,0 local lines={}
for f=1,(FRAMES or 5200) do
  local t=nanos() fire("OnTick") draw() local ms=(nanos()-t)/1e6
  sum=sum+ms n=n+1 worst=math.max(worst,ms)
  if ms>5 then slow=slow+1 if #lines<40 then lines[#lines+1]=string.format("  [%.3fs] frame %d: %.1f ms",uptime(),f,ms) end end
  if f>2400 and f%400==0 then local k=kinds[math.floor(f/400)%#kinds+1] k() lines[#lines+1]=string.format("  [%.3fs] other Lua, kind %d",uptime(),math.floor(f/400)%#kinds+1) end
  nap(math.max(0,5-ms))
end
print(string.format("frames %d from %.1f s on, mean %.2f ms, worst %.1f, longer than 5 ms: %d",n,first,sum/n,worst,slow)) for _,l in ipairs(lines) do print(l) end
