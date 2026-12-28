-- How runs look on their way: pictures tp_1 to tp_6, for comp4.py
local R=RealisticBlood setTick(1/60) seed(11) clear() World.defaultMat="Concrete" for x=94,107 do wallN(x,98) end for y=98,107 do wallW(94,y) end run(.2) Player.x=99 Player.y=101
local probe=R.Path.newEnd() for i=0,3 do R.Path.trace(probe,R.tile(96+i,98,0),96.4+i,98.6,.75-.07*i,0,-6,0,nil,true) R.Faces.splash(probe,.55) R.Faces.drop(probe,1,.2) end
local t=0 for k,s in ipairs({1.5,4,8,14,24,45}) do while t<s do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) t=t+1/60 end snap("shots/tp_"..k..".txt") end
