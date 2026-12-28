seed(3) clear() run(0.5)
local z=newChr("IsoZombie",102,100.5,math.pi) z.reaction="ShotHeadFwd" table.insert(Actors,z)
hit(Player,z,weapon("none",1,true,false))
print("puffs",#RB.Effects.puffs(),"threads",#RB.Effects.threads(),"air",#RB.Drops.air())
fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender")
for i=1,40 do run(1/30) fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
print("t=1.3 puffs",#RB.Effects.puffs(),"threads",#RB.Effects.threads(),"air",#RB.Drops.air(),"spots",#RB.Drops.spots())
die(z,0.8) print("pools",#RB.Pools.list()) for i=1,300 do run(1/30) fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
local p=RB.Pools.list()[1] print(p.kind,p.shape,p.scale,p.area,#p.pieces) fire("OnSave") print("ok",Draws)
