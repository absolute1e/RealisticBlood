-- Strings in the air, one after another, frame by frame: each keeps its own picture for its whole life, is there in every frame and moves without a jump.
-- Whether the frames of a picture follow each other smoothly is looked at by fs.py.
local R=RealisticBlood
local HZ=60
setTick(1/HZ)
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local Q,all={},0
local real=Renderer.renderPoly
Renderer.renderPoly=function(s,t,x1,y1,x2,y2,x3,y3,x4,y4,r,g,b,a,u1,v1,u2,v2,u3,v3,u4,v4)
  all=all+1
  if string.find(t.path,"RB_long") or string.find(t.path,"RB_thread") or string.find(t.path,"RB_strand") then Q[#Q+1]={p=t.path,u=u1,v=v1,x1+CAMX,y1+CAMY,x2+CAMX,y2+CAMY,x3+CAMX,y3+CAMY,x4+CAMX,y4+CAMY} end
  return real(s,t,x1,y1,x2,y2,x3,y3,x4,y4,r,g,b,a,u1,v1,u2,v2,u3,v3,u4,v4)
end
local weapons={{"bat",weapon("Blunt",1.5,false),0,1,1},{"pistol",weapon("none",1,true,false),1,2,1},{"shotgun",weapon("none",2,true,true),3,5,9}}
for _,w in ipairs(weapons) do
  local lo,hi,longs,shorts,n=99,0,0,0,0
  local gone,other,back,jump,most,root=0,0,0,0,0,0
  local calls,inAir,peak,frames=0,0,0,0
  for sd=1,40 do
    seed(sd) clear() World.defaultMat="Concrete" run(.2) Player.x=103 Player.y=100.5
    local z=newChr("IsoZombie",101,100.5,0) z.pose="stands" z.reaction=sd%2==0 and "ShotHeadFwd" or "ShotChest" table.insert(Actors,z)
    for i=1,w[5] do fire("OnWeaponHitCharacter",Player,z,w[2],1) end
    fire("OnTick")
    local list={}
    for _,p in ipairs(R.Drops.air()) do if p.kind=="thread" then list[#list+1]=p end end
    local l=0
    for _,p in ipairs(list) do if p.long then l=l+1 else shorts=shorts+1 end end
    longs=longs+l lo=math.min(lo,l) hi=math.max(hi,l)
    local keep,now0=R.Drops.air,R.now
    for f=0,42 do R.now=now0+f/60 Q={} all=0 fire("OnPostRender") calls=calls+#Q inAir=inAir+all peak=math.max(peak,all) frames=frames+1 end
    if R.Shapes.sheets.long then for _,p in ipairs(list) do
      n=n+1
      R.Drops.air=function() return {p} end
      local s=p.sheet
      local last,lastFrame=nil,-1
      for f=0,math.floor(p.life*HZ+1e-6)-1 do
        R.now=p.born+f/HZ+1e-6 Q={} fire("OnPostRender")
        local q=Q[1]
        if #Q~=1 then gone=gone+1 else
          -- which picture of the sheet, and which frame of it
          local cell=math.floor(q.v/s.dv+.01)*s.across+math.floor(q.u/s.du+.01)
          if cell%s.count~=p.look then other=other+1 end
          local k=math.floor(cell/s.count)
          if k<lastFrame then back=back+1 end
          lastFrame=k
          if last then for i=1,8 do local d=math.abs(q[i]-last[i]) most=math.max(most,d) if d>16 then jump=jump+1 end end end
          -- its rear end (the left side of the picture) begins in the wound
          if f==1 then local x,y=(q[1]+q[7])/2-((p.x-p.y)*64),(q[2]+q[8])/2-((p.x+p.y)*32-p.z*192) if x*x+y*y>100 then root=root+1 end end
          last=q
        end
      end
    end end
    R.Drops.air=keep R.now=now0
  end
  print(string.format("%-8s long %.1f (%d to %d), short %.1f a hit | images: strings %.1f, with drops and mist %.1f, most %d | largest step of a corner %.1f px",w[1],longs/40,lo,hi,shorts/40,calls/frames,inAir/frames,peak,most))
  if R.Shapes.sheets.long then
    ok(w[1]..": number of long strings",lo>=w[3] and hi<=w[4],lo,hi)
    ok(w[1]..": there in every frame",gone==0,gone,"of",n)
    ok(w[1]..": never another picture, never back",other==0 and back==0,other,back)
    ok(w[1]..": no jumps",jump==0,jump)
    ok(w[1]..": begins in the wound",root==0,root)
  end
end
Renderer.renderPoly=real
