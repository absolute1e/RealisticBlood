-- Strings and splashes in the air, one after another, frame by frame: nothing appears, vanishes or jumps. Bat, pistol, shotgun.
-- With OLD (a version before 3.2) only the images in a frame are counted.
local R=RealisticBlood
local HZ=60
setTick(1/HZ)
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local Q={}
local AIR_=0
local real=Renderer.renderPoly
Renderer.renderPoly=function(s,t,x1,y1,x2,y2,x3,y3,x4,y4,r,g,b,a,...)
  if string.find(t.path,"RB_strand") or string.find(t.path,"RB_long") or string.find(t.path,"RB_thread") then Q[#Q+1]={x1+CAMX,y1+CAMY,x2+CAMX,y2+CAMY,x3+CAMX,y3+CAMY,x4+CAMX,y4+CAMY} end
  AIR_=AIR_+1
  return real(s,t,x1,y1,x2,y2,x3,y3,x4,y4,r,g,b,a,...)
end
local NEW=R.Shapes.sheets.strand~=nil
local function area(q) return math.abs((q[1]*q[4]-q[3]*q[2])+(q[3]*q[6]-q[5]*q[4])+(q[5]*q[8]-q[7]*q[6])+(q[7]*q[2]-q[1]*q[8]))/2 end
-- the middle of one end of an image and its width
local function side(q,a,b) return (q[a]+q[b])/2,(q[a+1]+q[b+1])/2,math.sqrt((q[a]-q[b])^2+(q[a+1]-q[b+1])^2) end
local weapons={{"bat",weapon("Blunt",1.5,false),0,1,1},{"pistol",weapon("none",1,true,false),1,2,1},{"shotgun",weapon("none",2,true,true),3,5,9}}
local why={}
for _,w in ipairs(weapons) do
  local lo,hi,longs,shorts,all=99,0,0,0,0
  local jump,blink,root,thick,late,n,most,bends=0,0,0,0,0,0,0,{}
  local calls,frames,peak=0,0,0
  local inAir,most2=0,0
  for sd=1,40 do
    seed(sd) clear() World.defaultMat="Concrete" run(.2) Player.x=103 Player.y=100.5
    local z=newChr("IsoZombie",101,100.5,0) z.pose="stands" z.reaction=sd%2==0 and "ShotHeadFwd" or "ShotChest" table.insert(Actors,z)
    for i=1,w[5] do fire("OnWeaponHitCharacter",Player,z,w[2],1) end
    fire("OnTick")
    local list={}
    for _,p in ipairs(R.Drops.air()) do if p.kind=="thread" then list[#list+1]=p end end
    local l=0
    for _,p in ipairs(list) do if p.long then l=l+1 else shorts=shorts+1 end end
    longs=longs+l lo=math.min(lo,l) hi=math.max(hi,l) all=all+1
    local keep,now0=R.Drops.air,R.now
    for f=0,42 do R.now=now0+f/60 Q={} AIR_=0 fire("OnPostRender") inAir=inAir+AIR_ most2=math.max(most2,AIR_) calls=calls+#Q frames=frames+1 peak=math.max(peak,#Q) end
    for _,p in ipairs(NEW and list or {}) do if p.long or sd<=12 then
      R.Drops.air=function() return {p} end
      n=n+1
      local last,lastArea,began,ended=nil,0,false,false
      local x0,y0=(p.x-p.y)*64,(p.x+p.y)*32-p.z*192
      for f=0,math.floor(p.life*HZ)+3 do
        local age=f/HZ
        R.now=p.born+age Q={} fire("OnPostRender")
        local sum=0
        for _,q in ipairs(Q) do sum=sum+area(q) end
        if #Q>0 then
          if ended then blink=blink+1 why[#why+1]="again "..f end
          began=true
        elseif began and not ended then
          ended=true
          if lastArea>12 then blink=blink+1 why[#why+1]="cut "..(p.long and "long " or "short ")..f.." of "..math.floor(p.life*HZ).." area "..math.floor(lastArea) end
        end
        if last and #Q==#last then for i,q in ipairs(Q) do for k=1,8 do
          local d=math.abs(q[k]-last[i][k])
          most=math.max(most,d)
          if d>20 then jump=jump+1 end
        end end end
        -- more or less blood than in the frame before
        if last and age>.1 and age<p.life-.16 and lastArea>20 and (sum<lastArea*.6 or sum>lastArea*1.5) then late=late+1 why[#why+1]="amount "..f.." "..math.floor(lastArea).." "..math.floor(sum) end
        if p.long and #Q>0 and age>.05 and age<p.flow then
          local best,wr=99,0
          for _,q in ipairs(Q) do for e=1,2 do
            local x,y,wide=side(q,e==1 and 1 or 3,e==1 and 7 or 5)
            local d=math.abs(x-x0)+math.abs(y-y0)
            if d<best then best,wr=d,wide end
          end end
          if best>1.5 then root=root+1 end
          if age>p.flow*.85 then local _,_,wt=side(Q[1],1,7) if wr<=wt*1.3 then thick=thick+1 end end
        end
        last,lastArea=Q,sum
      end
      if not ended then blink=blink+1 why[#why+1]="never ends" end
      if p.long then
        local turn=0
        for i=2,p.n do local a,b=p.nodes[i-1],p.nodes[i] turn=turn+math.abs(a.c*b.s-a.s*b.c) end
        bends[#bends+1]=turn
      end
    end end
    R.Drops.air=keep R.now=now0
  end
  table.sort(bends)
  print(string.format("%-8s long %.1f (%d to %d), short %.1f a hit | images: average %.1f, most %d, with drops and mist %.1f, most %d | largest step %.1f px",w[1],longs/all,lo,hi,shorts/all,calls/frames,peak,inAir/frames,most2,most))
  if NEW then
    ok(w[1]..": number of long strings",lo>=w[3] and hi<=w[4],lo,hi)
    ok(w[1]..": none blinks or is cut off",blink==0,blink,"of",n)
    ok(w[1]..": no jumps",jump==0,jump)
    ok(w[1]..": as much blood as in the frame before",late==0,late)
    ok(w[1]..": begins in the wound and is thick there",root==0 and thick==0,root,thick)
    ok(w[1]..": bent",bends[1]>.15,bends[1],bends[math.floor(#bends/2)+1],bends[#bends])
  end
end
for i=1,math.min(6,#why) do print("  ",why[i]) end
Renderer.renderPoly=real
