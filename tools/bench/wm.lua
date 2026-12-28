-- Nothing is loaded or made when the first shot falls: all pictures were shown once before, all pieces for the floor were made.
local R=RealisticBlood
setTick(1/60)
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local function frame() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
World.rehearse=true if R.Render.rehearsals then R.Render.rehearsals=320 end Shown={} Splits=0 seed(3) clear() World.defaultMat="Concrete" for i=94,107 do wallN(i,98) end
local most,last=0,0
for i=1,180 do frame() most=math.max(most,Splits-last) last=Splits end
local n,miss=0,"" for name,s in pairs(R.Shapes.sheets) do n=n+1 if not Shown[s.file] then miss=miss.." "..name end end
for k=0,R.TURNED_SHEETS-1 do n=n+1 if not Shown["media/textures/RB/RB_floor_"..k..".png"] then miss=miss.." floor"..k end end
ok("every picture was shown before the first shot",miss=="",n,miss)
ok("pieces are made a few at a time",most<=8 and Splits>=480,Splits,"at most in a frame",most)
for i=1,420 do frame() end ok("the rehearsal leaves nothing behind",R.Store.count(false)==0 and R.Store.count(true)==0 and #R.Drops.air()==0 and not R.Effects.busy() and R.Drops.made.bit==0 and R.Drops.counts().bit==0 and #R.Effects.shown==0,R.Store.count(false),#R.Drops.air(),R.Drops.made.bit)
local before=Splits
Player.x=100.5 Player.y=102.5 local z=newChr("IsoZombie",100.5,99.6,0) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z)
for i=1,9 do fire("OnWeaponHitCharacter",Player,z,weapon("none",2,true,true),1) end
for i=1,120 do frame() end
ok("none is made for the first shot",Splits==before,Splits-before)
ok("the counter knows only what hangs",R.Floor.count>0 and R.Floor.count<400,R.Floor.count)
