-- TASK_FIX4 item В: ten shots of a shotgun from the same place at the same zombie. No two fans may look alike. Draw with:
--   comp4.py out.png, or v10.py for all ten side by side
local R=RealisticBlood setTick(1/60) local W=weapon("none",2,true,true) seed(3) for _=1,9 do ZombRand(9) end
local seen,same,near,pairsN={},0,0,0
for i=1,10 do clear() World.defaultMat=GROUND or "Concrete" run(.05) local z=newChr("IsoZombie",101.5,100.5,0) z.reaction="ShotChest" table.insert(Actors,z) Player.x=105.5 Player.y=100.5 Player.angle=math.pi for k=1,9 do fire("OnWeaponHitCharacter",Player,z,W,1) end run(1.4)
 local l={} R.Store.each(false,function(m) if m.turned=="burst" or m.turned=="spray" then l[#l+1]=m end end)
 for a=1,#l do for b=a+1,#l do if l[a].turned==l[b].turned and (l[a].x-l[b].x)^2+(l[a].y-l[b].y)^2<1 then pairsN=pairsN+1 if l[a].shape==l[b].shape then near=near+1 end end end end
 local n=#l..":" table.sort(l,function(a,b) return a.x*100+a.y<b.x*100+b.y end) for _,m in ipairs(l) do n=n..m.turned..m.shape.."/"..m.dir.." " end if seen[n] then same=same+1 end seen[n]=true
 z.gone=true snap(string.format("shots/v10_%s_%02d.txt",VER or "new",i)) end
print((same==0 and "ok   " or "FAIL ").."ten shots, all different",same) print((near<=pairsN*.05 and "ok   " or "FAIL ").."the same picture side by side",near,"of",pairsN)
