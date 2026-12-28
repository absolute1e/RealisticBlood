local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
setTick(1/30)
-- see-through fences let the blood pass, solid ones stop it
for _,kd in ipairs({"mesh","wire","wood"}) do local past,on=0,0 for s=1,8 do seed(s) clear() run(.2) for y=94,107 do edge("W",98,y,kd) end Player.x=101.5 Player.y=100.5
 local z=newChr("IsoZombie",98.8,100.5,0) table.insert(Actors,z) z.reaction="ShotHeadFwd" hit(Player,z,weapon("none",1,true,false)) run(1.5) for _,q in ipairs(RB.Drops.spots()) do if q.x<98 then past=past+1 end end on=on+#RB.Faces.marks() end print("fence",kd,"beyond",past,"on it",on) end
-- walls: no mark or pool behind
local bad=0 for s=1,15 do seed(s) clear() run(.2) for y=94,107 do wallW(98,y) end Player.x=101 Player.y=100.5 local z=newChr("IsoZombie",98.3+s*0.02,100.5,s) table.insert(Actors,z) z.reaction="ShotHeadFwd" hit(Player,z,weapon("none",2,true,true)) die(z,.5) run(9)
 for _,q in ipairs(RB.Drops.spots()) do for _,pc in ipairs(q.pieces or RB.Drops.pieces(q)) do if pc.tile.x<98 then bad=bad+1 end end end for _,p in ipairs(RB.Pools.list()) do for _,pc in ipairs(RB.Pools.pieces(p)) do if pc.tile.x<98 then bad=bad+1 end end end end ok("nothing behind the wall",bad==0,bad)
-- limit
seed(4) clear() run(.2) for i=1,30 do local z=newChr("IsoZombie",100.5,100.5,i) table.insert(Actors,z) z.reaction="ShotHeadFwd" Player.x=103 Player.y=100.5 hit(Player,z,weapon("none",2,true,true)) die(z,.3) end run(10)
local a=0 for _,p in ipairs(RB.Pools.list()) do a=a+p.area end print("30 kills on one tile: pools",#RB.Pools.list(),"area",a,"spots",#RB.Drops.spots())
-- limits hold
seed(6) clear() for i=1,150 do local z=newChr("IsoZombie",80+(i%15)*2,80+math.floor(i/15)*2,i) table.insert(Actors,z) z.reaction="ShotHeadFwd" Player.x=z.x+3 Player.y=z.y hit(Player,z,weapon("none",2,true,true)) run(.1) z.dead=true fire("OnZombieDead",z) z.floor=true run(.05) assert(#RB.Drops.air()<=RB.limits().drops) end run(20) print("150 kills",#RB.Drops.spots(),#RB.Pools.list(),RB.limits().spots,RB.limits().pools)
