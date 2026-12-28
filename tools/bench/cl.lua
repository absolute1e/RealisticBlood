-- Only the clouds of shotgun hits, at several moments, on four floors: cl_<version>_<floor>_<seed>_<moment>, measured by cl.py. CLTAG names the version.
local R=RealisticBlood
local TAG=(R.Shapes.sheets.tall or R.Shapes.sheets.trail) and (R.Shapes.sheets.strand and "E" or "new") or "G"
setTick(1/60)
local W=weapon("none",2,true,true)
local function frame() fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end
for _,m in ipairs({"Grass","Wood","Ceramic","Concrete"}) do for sd=1,10 do
  seed(sd*13) clear() World.defaultMat=m run(.2) Player.x=103 Player.y=100.5
  local z=newChr("IsoZombie",101,100.5,0) z.pose="stands" z.reaction="ShotHeadFwd" table.insert(Actors,z)
  for i=1,9 do fire("OnWeaponHitCharacter",Player,z,W,1) end
  local k=0
  for f=1,36 do frame() if f==6 or f==12 or f==18 or f==27 or f==36 then k=k+1
    -- only the clouds
    local keep=R.Drops.air
    R.Drops.air=function() local l={} for _,p in ipairs(keep()) do if p.kind=="puff" then l[#l+1]=p end end return l end
    snap("shots/cl_"..TAG.."_"..m.."_"..sd.."_"..k..".txt")
    R.Drops.air=keep
  end end
end end
