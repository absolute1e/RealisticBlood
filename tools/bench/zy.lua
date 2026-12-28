-- how much blood comes to the walls: the same seed before every shot
local R=RealisticBlood
setTick(1/60)
local n={drop=0,splash=0,close=0,speck=0}
for k in pairs(n) do local f=R.Faces[k] R.Faces[k]=function(...) n[k]=n[k]+1 return f(...) end end
local arms={{weapon("none",2,true,true),9},{weapon("none",1,true,false),1},{weapon("Blunt",1.5,false),1}}
local spots,all,gone=0,0,0
for sd=1,20 do
  seed(sd*7) clear() World.defaultMat="Wood" for i=94,107 do wallN(i,95) wallW(94,i) end run(.3) Player.x=101 Player.y=101
  for k=0,15 do seed(sd*100+k)
    local z=newChr("IsoZombie",95.4+k%4*2.6,95.4+math.floor(k/4)*2.4,k) z.pose="stands" z.reaction=k%2==0 and "ShotHeadFwd" or "ShotChest" table.insert(Actors,z) Player.x=z.x+1.5 Player.y=z.y+1.5
    local w=arms[k%3+1] for i=1,w[2] do fire("OnWeaponHitCharacter",Player,z,w[1],1) end z.gone=true
    for i=1,60 do fire("OnTick") end
  end
  R.Store.each(false,function(m) if m.axis then all=all+1 if m.kind=="spot" then spots=spots+1 end end end)
end
print(string.format("calls: drop %.1f splash %.1f close %.1f speck %.1f | marks %.1f drops %.1f",n.drop/20,n.splash/20,n.close/20,n.speck/20,all/20,spots/20))
