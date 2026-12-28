-- One splash over every kind of joint: pictures wn_<n>, looked at by wn.py. 1 wall and wall, 2 wall and window, 3 window and wall, 4 wall and door,
-- 5 into a corner, 6 around an outer corner, 7 in the middle of the glass, 8 empty window.
local R=RealisticBlood
setTick(1/60)
local function frame() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
local function window(d,x,y,kind) edge(d,x,y,"frame") edge(d,x,y,kind or "glass") end
local scenes={
  {function() for i=94,107 do wallN(i,98) end end,2,100.02,.55},
  {function() for i=94,107 do if i==100 then window("N",i,98) else wallN(i,98) end end end,2,99.95,.5},
  {function() for i=94,107 do if i==99 then window("N",i,98) else wallN(i,98) end end end,2,100.05,.5},
  {function() for i=94,107 do if i==100 then edge("N",i,98,"door") else wallN(i,98) end end end,2,99.95,.5},
  {function() for i=100,107 do wallN(i,98) end for i=98,107 do wallW(100,i) end end,2,100.1,.5},
  {function() for i=94,99 do wallN(i,98) end for i=90,97 do wallW(100,i) end end,2,99.9,.5},
  {function() for i=94,107 do if i==100 then window("N",i,98) else wallN(i,98) end end end,2,100.45,.5},
  {function() for i=94,107 do if i==100 then window("N",i,98,"broken") else wallN(i,98) end end end,2,99.95,.5},
}
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
for n,s in ipairs(scenes) do
  seed(3) clear() World.defaultMat="Concrete" s[1]() run(.2) Player.x=100.5 Player.y=102
  local axis,u,h=s[2],s[3],s[4]
  local probe=R.Path.newEnd()
  local x,y=axis==1 and 98.5 or u,axis==1 and u or 98.5
  R.Path.trace(probe,R.tile(math.floor(x),math.floor(y),0),x,y,h+R.Path.FALL*.0069,axis==1 and -6 or 0,axis==1 and 0 or -6,0,nil,true)
  if probe.what~="face" then print("FAIL no wall in scene",n,probe.what) else
    seed(8) R.Faces.splash(probe,.62)
    -- only the splash, without its runs
    R.Store.each(false,function(m) if m.kind=="trail" then R.Store.remove(m) end end)
    for i=1,30 do frame() end
    local pieces=0 R.Store.each(false,function(m) if m.kind=="wall" and m.pieces then pieces=#m.pieces end end)
    print("scene",n,"pieces",pieces)
    snap("shots/wn_"..n..".txt")
  end
end
