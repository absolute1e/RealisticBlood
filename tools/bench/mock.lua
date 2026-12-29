-- fake PZ world
local floor=math.floor
World={walls={},tables={},holes={},water={},stairs={},stains={},wallstains={},paused=false,raining=false,visible=true}
local handlers={}
Events=setmetatable({},{__index=function(t,k) local e={Add=function(f) assert(f,k); handlers[k]=handlers[k] or {}; table.insert(handlers[k],f) end}; rawset(t,k,e); return e end})
function fire(name,...) local a={...}; for _,f in ipairs(handlers[name] or {}) do f(a[1],a[2],a[3],a[4]) end end
local function opt(v) return {value=v,getValue=function(s) return s.value end} end
Opts={}
PZAPI={ModOptions={create=function() return {
 addTickBox=function(s,id,n,v) Opts[id]=opt(v) return Opts[id] end,
 addSlider=function(s,id,n,a,b,st,v) Opts[id]=opt(v) return Opts[id] end,
 addComboBox=function(s,id) local o=opt(1) o.n=0 o.addItem=function(q,x,sel) q.n=q.n+1 if sel then q.value=q.n end end Opts[id]=o return o end} end}}
function getText(s) return s end
Blood={value=3,getValue=function(s) return s.value end,setValue=function(s,v) s.value=v; Blood.log=(Blood.log or "")..v.." " end}
local so={getOptionByName=function(_,n) assert(n=="BloodLevel") return Blood end}
function getSandboxOptions() return so end
local md={} ModData={getOrCreate=function(k) md[k]=md[k] or {} return md[k] end}
function save() SavedLevel=Blood.value end
local tick=1/30
function setTick(t) tick=t end
local gt={getMinutesPerDay=function() return 90 end,getMultipliedSecondsSinceLastUpdate=function() return tick end}
function getGameTime() return gt end
function getClimateManager() return {isRaining=function() return World.raining end} end
function isGamePaused() return World.paused end
WeaponCategory={AXE="axe",BLUNT="blunt",IMPROVISED="imp",LONG_BLADE="long",SMALL_BLADE="small",SMALL_BLUNT="sblunt",SPEAR="spear",UNARMED="unarmed"}
-- the flags the game has; asking a tile for another one is an error there
IsoFlagType={} for q in string.gmatch("collideW collideN solidfloor noStart windowW windowN hidewalls exterior NoWallLighting doorW doorN transparentW transparentN WallOverlay FloorOverlay vegitation burning burntOut unflamable cutW cutN tableN tableNW tableW tableSW tableS tableSE tableE tableNE halfheight HasRainSplashes HasRaindrop solid trans pushable solidtrans invisible floorS floorE shelfS shelfE alwaysDraw ontable transparentFloor climbSheetW climbSheetN climbSheetTopN climbSheetTopW attachtostairs sheetCurtains waterPiped HoppableN HoppableW bed blueprint canPathW canPathN blocksight climbSheetE climbSheetS climbSheetTopE climbSheetTopS makeWindowInvincible water canBeCut canBeRemoved taintedWater smoke attachedN attachedS attachedE attachedW attachedFloor attachedSurface attachedCeiling attachedNW ForceAmbient WallSE WindowN WindowW FloorHeightOneThird FloorHeightTwoThirds CantClimb diamondFloor attachedSE TallHoppableW WallWTrans TallHoppableN WallNTrans container DoorWallW DoorWallN WallW WallN WallNW SpearOnlyAttackThrough forceRender open SpriteConfig BlockRain EntityScript isEave openAir HasLightOnSprite unlit NeverCutaway DoubleDoor1 DoubleDoor2 IsFloorAttached FloorAttachmentN FloorAttachmentS FloorAttachmentE FloorAttachmentW MAX","%S+") do IsoFlagType[q]=q end BloodBodyPartType=setmetatable({},{__index=function(_,k) return k end})
Vector3f={new=function() return {} end} IsoDirections={N="N"}
function instanceof(o,c) return o.class==(c=="IsoDeadBody" and "body" or c) end
local function k(x,y,z) return x..","..y..","..z end
World.mat={} World.defaultMat="Ceramic" World.solidObj={} World.trees={} World.fence={} World.vehicles={} World.people=nil World.snow=false World.cut=0
local info={getR=function() return LIGHT[1] end,getG=function() return LIGHT[2] end,getB=function() return LIGHT[3] end}
local squares={}
local Sq={}
Sq.__index=Sq
function Sq:TreatAsSolidFloor() return self.solid end
function Sq:isSolidFloor() return self.solid end
function Sq:isWaterSquare() return World.water[self.k]==true end
function Sq:HasStairs() return World.stairs[self.k]==true end
function Sq:isOutside() return true end
-- World.edges["W"..k] = list of {class=,flags={},props={},open=,...}
World.edges={}
-- Things with a picture: World.things[k] = list of {name=sprite, pic={w,h,ox,oy}, class=, type=, flags={}, props={}, alpha=, wind=, writes=true if the game writes its depth, how=for comp4, top=}. World.translucent[name]: as tileGeometry.txt says.
World.things={} World.translucent={} World.rugs={}
local Bare={getSprite=function() return nil end,getAlpha=function() return 1 end,getWindRenderEffects=function() return nil end,getType=function() return nil end,getOffsetX=function() return 64 end,getOffsetY=function() return 192 end,getRenderYOffset=function() return 0 end,getForwardIsoDirection=function() return "N" end}
Bare.__index=Bare
IsoObjectType=IsoObjectType or setmetatable({},{__index=function(_,q) return q end})
TileGeometryManager={getInstance=function() return {getModIDs=function() return {size=function() return 1 end,get=function() return "game" end} end,getTileProperty=function(_,mod,set,col,row,what) assert(mod=="game" and what=="Translucent" and col<8 and col==floor(col) and row==floor(row)) return World.translucent[set.."_"..(row*8+col)] and "true" or nil end} end}
local function two(v) local n=1 while n<v do n=n*2 end return n end
local pics={}
local function picture(t) local q=pics[t.name] if q then return q end local p=t.pic q={path="thing/"..t.name,isReady=function() return true end,getWidth=function() return p[1] end,getHeight=function() return p[2] end,getOffsetX=function() return p[3] end,getOffsetY=function() return p[4] end,getWidthOrig=function() return 128 end,
 getXStart=function() return 0 end,getYStart=function() return 0 end,getXEnd=function() return p[1]/two(p[1]) end,getYEnd=function() return p[2]/two(p[2]) end} pics[t.name]=q return q end
local function dress(o,t) o.getSprite=function() return {getName=function() return t.name end,getTextureForCurrentFrame=function(_,d) assert(d) return picture(t) end} end
 o.getAlpha=function(_,i) assert(i) return t.alpha or 1 end o.getWindRenderEffects=function() return t.wind and {} or nil end o.getType=function() return t.type end o.getSurfaceOffsetNoTable=function() return t.top or 0 end return o end
-- the object of a thing stays the same one, and pictures can be hung on it; what hangs has to take the depth of the object, or it is below its surface and not seen
local function thingObj(t,sq) if t.obj then return t.obj end local o=dress(setmetatable({},Bare),t) o.class=t.class o.isTableSurface=function() return t.props~=nil and t.props.IsTable~=nil end o.getContainer=function() return nil end
 o.getProperties=function() return {get=function(_,n) return t.props and t.props[n] end,has=function(_,f) assert(f,"isoPropertyType is null") return t.flags~=nil and t.flags[f]==true end} end hangable(o,{},sq,true) t.obj=o return o end
function thing(x,y,z,t) local key=k(x,y,z) World.things[key]=World.things[key] or {} table.insert(World.things[key],t) if t.see~=false and not t.writes then World.translucent[t.name]=t.marked~=false or nil end end
function attachable(o,sq) local at={} local al={size=function() return #at end,get=function(_,i) assert(at[i+1]) return at[i+1] end,indexOf=function(_,q) for i=1,#at do if at[i]==q then return i-1 end end return -1 end}
 o.AttachExistingAnim=function(_,spr,ox,oy,a,b,c,d,tint) local r=spr.tex local pr=spr:getProperties() assert(r and ox==0 and oy==0 and tint and r.ox and pr:has('WallOverlay') and (pr:has('attachedN') or pr:has('attachedW')) and not pr:has('FloorOverlay'),'wall piece') local i={spr=spr,alpha=1} i.SetAlpha=function(s,v) assert(v>=0 and v<=1) s.alpha=v end i.SetTargetAlpha=function() end at[#at+1]=i Hangs=(Hangs or 0)+1 sq.dirty=true end
 o.getAttachedAnimSprite=function() return al end o.RemoveAttachedAnim=function(_,i) assert(at[i+1]) table.remove(at,i+1) sq.dirty=true end return at end
local function edgeObj(e,d) local o=setmetatable({class=e.class or "IsoObject"},Bare) local flags=e.flags or {} local props=e.props or {}
 o.getProperties=function() return {get=function(_,n) return props[n] end,has=function(_,f) assert(f,"isoPropertyType is null") return flags[f]==true or flags[string.gsub(f,"[NW]$","")]==true and string.sub(f,-1)==d end} end
 o.isTableSurface=function() return false end o.getSurfaceOffsetNoTable=function() return 0 end o.getContainer=function() return nil end
 o.isNorth=function() return d=="N" end o.isDoor=function() return e.door==true end o.IsOpen=function() return e.open==true end o.isSmashed=function() return e.smashed==true end
 o.isDestroyed=function() return false end o.isBarricaded=function() return e.barricaded==true end if e.thing then dress(o,e.thing) end return o end
local function obj(mat,h,solid,table_,cont,fl) return setmetatable({isFloorObj=fl,getProperties=function() return {get=function(_,n) return n=="FootstepMaterial" and mat or nil end,has=function(_,f) return (fl and f=="solidfloor") or (f=="solid" and solid=="solid") or (f=="solidtrans" and solid=="solidtrans") end} end,
 isTableSurface=function() return table_==true end,getSurfaceOffsetNoTable=function() return h or 0 end,getContainer=function() return cont end},Bare) end
function Sq:floorObj() if not self.solid then return nil end if not self.fo then local o=obj(nil,0,nil,false,nil,true) local at={} local sq=self
  o.getProperties=function() return {get=function(_,n) local m=World.mat[sq.k] or World.defaultMat if m=="Tiles" then return n=="Material" and "Brick" or n=="MoveType" and "FloorTile" or nil end return n=="FootstepMaterial" and m or nil end,has=function(_,f) return f=="solidfloor" end} end
  hangable(o,at,sq) self.fo=o end return self.fo end
function hangable(o,at,sq,isThing)
  local al={size=function() return #at end,get=function(_,i) assert(at[i+1]) return at[i+1] end,indexOf=function(_,q) for i=1,#at do if at[i]==q then return i-1 end end return -1 end}
  o.at=at o.AttachExistingAnim=function(_,spr,ox,oy,a,b,c,d,tint) assert(spr.tex and ox==floor(ox) and oy==floor(oy) and tint) local pr=spr:getProperties() local cling=pr:has('WallOverlay') and pr:has('attachedN') and not pr:has('FloorOverlay') if cling then assert(isThing and ox==0 and oy==0 and spr.tex.ox and spr.tex.oy>=0,'a thing only') end local i={spr=spr,sx=cling and spr.tex.ox or -ox,sy=cling and spr.tex.oy or -oy,alpha=1,tint=tint,cling=cling} i.SetAlpha=function(s,v) assert(v>=0 and v<=1) s.alpha=v end i.SetTargetAlpha=function() end at[#at+1]=i Hangs=(Hangs or 0)+1 sq.dirty=true end
  o.getAttachedAnimSprite=function() return al end o.RemoveAttachedAnim=function(_,i) assert(at[i+1]) table.remove(at,i+1) sq.dirty=true end end
-- a rug is an object of its own over the floor (MoveType=FloorRug, attachedFloor), without a material for steps
function Sq:rugObj() if not World.rugs[self.k] then return nil end if not self.ro then local t={name=World.rugs[self.k],pic={128,64,0,192}} local o=dress(obj(nil,0),t) o.getProperties=function() return {get=function(_,n) return n=='MoveType' and 'FloorRug' or nil end,has=function(_,f) return f=='attachedFloor' end} end hangable(o,{},self,true) self.ro=o end return self.ro end
LIGHT={1,1,1} function Sq:getVertLight(i,p) assert(p) local r,g,b=floor(LIGHT[1]*255+.5),floor(LIGHT[2]*255+.5),floor(LIGHT[3]*255+.5) return 255*16777216+b*65536+g*256+r-4294967296 end
function Sq:getFloor() return self:floorObj() end function Sq:invalidateRenderChunkLevel(f) assert(f) Invalid=(Invalid or 0)+1 local k=math.floor(self.x/8)..','..math.floor(self.y/8)..','..RealisticBlood.Floor.frame InvSeen=InvSeen or {} if not InvSeen[k] then InvSeen[k]=true Redraws=(Redraws or 0)+1 end end FBORenderChunk={DIRTY_REDRAW=1024}
function Sq:getObjects() local l={} if self.solid then l[1]=self:floorObj() else l[1]=obj(World.mat[self.k] or World.defaultMat) end
  if World.tufts and World.tufts(self.x,self.y) then local o=obj(nil,0,nil,false,nil) o.getProperties=function() return {get=function() return nil end,has=function(_,f) return f=='canBeRemoved' or f=='attachedFloor' end} end l[#l+1]=o end
  if World.tables[self.k] then l[#l+1]=obj(nil,World.tables[self.k],"solidtrans",true,nil) end
  if World.solidObj[self.k] then l[#l+1]=obj(nil,0,"solid",false,{}) end
  for _,d in ipairs{"W","N"} do
   if World.walls[d..self.k] then l[#l+1]=edgeObj({flags={cut=true,collide=true}},d) end
   for _,e in ipairs(World.edges[d..self.k] or {}) do l[#l+1]=edgeObj(e,d) end end
  if self:rugObj() then l[#l+1]=self:rugObj() end
  for _,t in ipairs(World.things[self.k] or {}) do l[#l+1]=thingObj(t,self) end
  return {size=function() return #l end,get=function(_,i) return l[i+1] end,indexOf=function(_,q) for i=1,#l do if l[i]==q then return i-1 end end return -1 end} end
function Sq:getBuilding() return World.house and World.house(self.x,self.y) or nil end
function Sq:isStairBlockedTo() return false end
function Sq:isSeen(i) assert(i) return World.visible end
function Sq:HasTree() return World.trees[self.k]==true end
function Sq:getVehicleContainer() return World.vehicles[self.k] end
function Sq:getMovingObjects() local l={} for _,a in ipairs(Actors) do if a.class~="body" and not a.gone and floor(a.x)==self.x and floor(a.y)==self.y then l[#l+1]=a end end return {size=function() return #l end,get=function(_,i) return l[i+1] end} end
BodyScans=0
function Sq:getStaticMovingObjects() BodyScans=BodyScans+1 local l={} for _,a in ipairs(Actors) do if a.class=="body" and not a.gone and floor(a.x)==self.x and floor(a.y)==self.y and floor(a.z)==self.z then l[#l+1]=a end end return {size=function() return #l end,get=function(_,i) return l[i+1] end} end
function Sq:getX() return self.x end function Sq:getY() return self.y end function Sq:getZ() return self.z end
function Sq:getPlayerCutawayFlag(p,t) assert(t) if type(World.cut)=='function' then return World.cut(self.x,self.y,self.z) end return World.cut end
-- the object a wall is, with what hangs on it; a new one when the wall was built anew
function Sq:getWall(north) local d=north and 'N' or 'W' local e=World.walls[d..self.k] and {flags={cut=true,collide=true}} or nil for _,q in ipairs(World.edges[d..self.k] or {}) do if q.flags and (q.flags.cut or q.flags['cut'..d]) then e=e or q end end
 if not e then self['w'..d]=nil return nil end local o=self['w'..d] if o then return o end o=edgeObj(e,d) o.at=attachable(o,self) self['w'..d]=o return o end
function getTimestampMs() return math.floor(nanos()/1e6) end
function Sq:getApparentZ(fx,fy) return self.z+(1-fy) end
function Sq:isBlockedTo(o)
  if o.x<self.x then return World.walls["W"..self.k]==true end
  if o.x>self.x then return World.walls["W"..o.k]==true end
  if o.y<self.y then return World.walls["N"..self.k]==true end
  if o.y>self.y then return World.walls["N"..o.k]==true end
  return false end
function Sq:getLightInfo() return info end
function Sq:isCouldSee() return World.visible end
function Sq:DoSplat(n,_,flag) table.insert(World.wallstains,{n=n,flag=flag,x=self.x,y=self.y,z=self.z}) end
function Sq:getChunk() return {addBloodSplat=function(_,x,y,z,t) assert(t>=0 and t<=20) table.insert(World.stains,{x=x,y=y,z=z,t=t}) end} end
World.unloaded=nil
local cell={getGridSquare=function(_,x,y,z)
  if World.unloaded and World.unloaded(x,y) then return nil end
  assert(x==floor(x) and y==floor(y) and z==floor(z),"non-integer square")
  local kk=k(x,y,z) local s=squares[kk]
  if not s then s=setmetatable({x=x,y=y,z=z,k=kk,solid=((z==0 or World.upper and z==1) and not World.holes[kk])},Sq) squares[kk]=s end
  return s end}
function cell:gridSquareIsSnow() return World.snow end
function cell:getZombieList() local l={} for _,a in ipairs(Actors) do if a.class=='IsoZombie' and not a.gone then l[#l+1]=a end end return {size=function() return #l end,get=function(_,i) return l[i+1] end} end
function getCell() return cell end
function wallW(x,y) World.walls["W"..k(x,y,0)]=true end
function wallN(x,y) World.walls["N"..k(x,y,0)]=true end
Tex={} function getTexture(n) if Tex[n] then return Tex[n] end Tex[n]={isReady=function() return not TexLate end,path=n,split=function(_,nm,x,y,w,h) assert(nm=='RB_piece') Splits=(Splits or 0)+1 return {splitIcon=function() LastIcon={path=n,r={x,y,w,h},setOffsetX=function(s,v) assert(v==floor(v)) s.ox=v end,setOffsetY=function(s,v) assert(v==floor(v)) s.oy=v end,setWidth=function(s,v) assert(v%1==0) s.w=v end,setHeight=function(s,v) assert(v%1==0) s.h=v end,setRegion=function(s,x,y,w,h) s.w,s.h=w,h assert(w>0 and h>0 and w<=128 and (h<=64 or h<=194 and string.find(n,'RB_trail')) and x>=0 and y>=0 and x+w<=2048 and y+h<=2048 and x==floor(x) and y==floor(y),'region') s.r={x,y,w,h} Regions=(Regions or 0)+1 end} return LastIcon end} end,getWidth=function() return 128 end,getHeight=function() return 64 end,getOffsetX=function() return 0 end,getOffsetY=function() return 0 end} return Tex[n] end
KINDS={mesh={flags={cut=true,collide=true,transparent=true,TallHoppable=true,SpearOnlyAttackThrough=true},props={Material="MetalWire",FenceTypeHigh="Metal"}},
 wire={flags={Hoppable=true,collide=true,cut=true},props={FenceTypeLow="Barbwire",Material="Wood"}},
 wood={flags={cut=true,collide=true,TallHoppable=true},props={FenceTypeHigh="Wood",Material="Wood",MaterialType="Wood_Solid"}},
 low={flags={Hoppable=true,collide=true,cut=true},props={FenceTypeLow="Wood",Material="Wood",CloseSneakBonus="1000"}},
 frame={flags={cut=true,collide=true,Window=true}},glass={class="IsoWindow"},broken={class="IsoWindow",smashed=true},
 door={class="IsoDoor",open=false},doorOpen={class="IsoDoor",open=true}}
function edge(d,x,y,kind) local key=d..k(x,y,0) World.edges[key]=World.edges[key] or {} table.insert(World.edges[key],KINDS[kind]) World.edges[key].kind=World.edges[key].kind or kind end
-- characters
local Chr={} Chr.__index=Chr
function Chr:getX() return self.x end function Chr:getY() return self.y end function Chr:getZ() return self.z end
function Chr:getAnimAngleRadians() return self.angle end
function Chr:isOnFloor() return self.floor==true end
function Chr:isCrawling() return self.crawl==true end
function Chr:isFallOnFront() return self.front==true end
function Chr:isSkeleton() return false end function Chr:isAnimal() return false end
function Chr:isDoShove() return self.shove==true end function Chr:isAimAtFloor() return self.aimFloor==true end
function Chr:isCriticalHit() return self.crit==true end
function Chr:isOnFire() return self.fire==true end function Chr:isKilledByFall() return self.fell==true end
function Chr:getHitReaction() return self.reaction or "" end
function Chr:getVariableString(n) assert(n=="ZombieHitReaction") return self.zr or "" end
function Chr:playBloodSplatterSound() self.sounds=(self.sounds or 0)+1 end
function Chr:getHitHeadWhileOnFloor() return self.hitHead or 0 end
function Chr:isHitLegsWhileOnFloor() return self.hitLegs==true end
function Chr:isDead() return self.dead==true end
function Chr:getCurrentSquare() return self:getSquare() end
function Chr:getStaticMovingObjectIndex() return self.gone and -1 or 0 end
function Chr:getSquare() if self.gone then return nil end return cell:getGridSquare(floor(self.x),floor(self.y),floor(self.z)) end
function Chr:getModData() self.md=self.md or {} return self.md end
function Chr:hasAnimationPlayer() return self.noModel~=true end
-- A skeleton in space. The lengths are not those the mod assumes. tilt: how far each part of the spine leans, forward is positive, 0 is upright.
SIZE=1 local LEN={spine=.11,chest=.15,neck=.25,head=.09,mid=.1,thigh=.43,calf=.43}
POSES={stands={hip=.92,tilt={0,.05,.1,.05},leg={{.1,-.1},{-.1,-.3}}},leans={hip=.88,tilt={.5,.75,.95,.9},leg={{.3,-.2},{-.2,-.5}}},bowed={hip=.86,tilt={.55,.9,1.35,1.95},leg={{.35,-.25},{.1,-.4}}},
 back_leaning={hip=.88,tilt={-.4,-.6,-.7,-.6},leg={{.3,0},{.1,-.3}}},kneels={hip=.5,tilt={.3,.5,.6,.5},leg={{.1,-1.5},{.2,-1.5}}},sits={hip=.12,tilt={-.1,.05,.2,.2},leg={{1.5,1.55},{1.4,1.6}}},
 crawls={hip=.14,tilt={1.35,1.25,1.15,1.0},leg={{-1.5,-1.5},{-1.45,-1.55}}},falling={hip=.70,tilt={-.7,-.9,-1.0,-.8},leg={{1.0,-.3},{.9,-.2}}},dropping={hip=.35,tilt={-.8,-1.0,-1.1,-1.0},leg={{1.2,.2},{1.1,.1}}},
 back={hip=.09,tilt={-1.57,-1.57,-1.57,-1.57},leg={{1.57,1.57},{1.5,1.6}}},front={hip=.09,tilt={1.57,1.57,1.57,1.57},leg={{-1.57,-1.57},{-1.5,-1.6}}}}
function Chr:pose3() if self.pose then return POSES[self.pose] end if self.floor then return self.front and POSES.front or POSES.back end if self.crawl then return POSES.crawls end
 local l=self.lean or 0 if l==0 then return POSES.stands end return l>0 and POSES.leans or POSES.back_leaning end
-- place of a bone: tiles on the map, and tiles above the floor
function Chr:bone3(b) local p=self:pose3() local f,s,h=0,0,p.hip local a=self.angle local n=self.size or SIZE
 local function out() f,s=f*n,s*n return self.x+math.cos(a)*f-math.sin(a)*s,self.y+math.sin(a)*f+math.cos(a)*s,h*n end
 if b==2 then return out() end
 if b>=20 then local L=b<24 local leg=p.leg[L and 1 or 2] s=L and -.1 or .1 local k=(b-20)%4 if k>=1 then f,h=f+math.sin(leg[1])*LEN.thigh,h-math.cos(leg[1])*LEN.thigh end if k>=2 then f,h=f+math.sin(leg[2])*LEN.calf,h-math.cos(leg[2])*LEN.calf end h=math.max(.04,h) return out() end
 local names={"spine","chest","neck","head","mid"} local last=b>=8 and 3 or b-2 for i=1,last do local t=p.tilt[math.min(i,4)] f,h=f+math.sin(t)*LEN[names[i]],h+math.cos(t)*LEN[names[i]] end
 if b>=8 then local L=b<13 s=L and -.19 or .19 h=math.max(.05,h-.03) if b==9 or b==15 then f=f+.12 h=math.max(.05,h-.23) end end return out() end
function Chr:bonePos(b) local x,y=self:bone3(b) return x,y end
function Chr:DoSwingCollisionBoneCheck(z,b,r) BoneAsks=(BoneAsks or 0)+1 if z.badBones then error("no such bone") end local x,y=z:bonePos(b) return (x-self.x)^2+(y-self.y)^2<r*r end
function Chr:setX(v) self.x=v return v end function Chr:setY(v) self.y=v return v end
function Chr:isRagdollSimulationActive() return self.ragdoll==true end function Chr:isKnockedDown() return self.knocked==true end function Chr:isGettingUp() return self.rising==true end
function Chr:getCurrentStateName() return self.floor and not self.ragdoll and not self.knocked and "ZombieOnGroundState" or "ZombieIdleState" end function Chr:isFakeDead() return self.fake==true end function Chr:isReanimatedForGrappleOnly() return self.carried==true end function Chr:isSitAgainstWall() return self.sit==true end function Chr:getVariableBoolean(n) assert(n=="onknees") return self.knees==true end
function Chr:getVehicle() return self.vehicle end
function Chr:getPlayerNum() return 0 end function Chr:isLocalPlayer() return true end
function Chr:addBlood(p,a,b,c) assert(p) self.blood=(self.blood or 0)+1 self.parts=(self.parts or '')..p..' ' end
function Chr:getAngle() return self.angle end
Redrawn=0
function Chr:render(x,y,z,light,child,wall,shader) assert(self.class=="body" and light==self:getSquare():getLightInfo(0) and child==true and wall==false and shader==nil and not MaskOff) Redrawn=Redrawn+1 self.redrawn=(self.redrawn or 0)+1
 if Record then emit("B",x,y,z,self.angle,self.front and 1 or 0) end end
function newChr(class,x,y,angle) return setmetatable({class=class,x=x,y=y,z=0,angle=angle or 0},Chr) end
Player=newChr("IsoPlayer",100,100,0)
function getPlayer() return Player end
function Chr:isLocalPlayer() return true end
function getSpecificPlayer(i) return i==0 and Player or nil end
FPS=60 function getAverageFPS() return FPS end
function getCPUTime() return 2 end function getGPUTime() return 3 end UIFont={Small=1} function getTextManager() return {DrawString=function() end} end
function getNumActivePlayers() return 1 end
function weapon(cat,dmg,ranged,falloff) return {class='HandWeapon',splat=true,isSplatBloodOnNoDeath=function(s) return s.splat end,setSplatBloodOnNoDeath=function(s,v) s.splat=v end,getFullType=function() return 'Base.'..(ranged and (falloff and 'Shotgun' or 'Pistol') or cat) end,getProjectileCount=function() return falloff and 9 or 1 end,isRanged=function() return ranged==true end,isRequiresEquippedBothHands=function(s) return s.both==true end,isRangeFalloff=function() return falloff==true end,
 getProjectileCount=function() return falloff and 9 or 1 end,getMaxDamage=function() return dmg end,isOfWeaponCategory=function(_,c) assert(c) return c==cat end} end
-- drawing
Draws=0 Record=false
local masks=0
IsoSpriteManager={instance={}}
IsoSprite={CreateSprite=function() local pr={} return {getProperties=function() return {set=function(_,n) pr[n]=true end,has=function(_,n) return pr[n]==true end} end,LoadSingleTexture=function(s,p) s.path=p if p=='RB_piece_Icon' then s.tex=LastIcon end end} end}
Anchor=nil CAMX,CAMY=-959.6,5860.3
IsoSpriteInstance={new=function(sp) return {setScale=function() end,render=function(s,obj,x,y,z,dir,ox,oy,c,prep) assert(MaskOff or Locked,"mask") MaskOff=true assert(obj==Carrier and Carrier.out,"carrier") assert(c.a==0) assert(x==x and y==y and z==z) Anchor=x+y+2*z end} end}
local function num(v) assert(type(v)=="number" and v==v and v>-1e8 and v<1e8,"bad number") return v end
Blend=770 Locked=false local cutAt=0 Renderer={glEnable=function(_,n) assert(n==3008) end,glAlphaFunc=function(_,f,v) assert(f==516) cutAt=v end,glColorMask=function(_,a,b,c,d) assert(a==b and b==c and c==d) Locked=a==0 end,glBlendFunc=function(_,a,b) assert(b==771) Blend=a end,glDepthMask=function(_,v) MaskOff=not v end,renderPoly=function(_,t,x1,y1,x2,y2,x3,y3,x4,y4,r,g,b,a,u1,v1,u2,v2,u3,v3,u4,v4)
 if x1==-90 and y3==-89 then Shown=Shown or {} Shown[t.path]=true return end if Locked then assert(not MaskOff and Anchor and cutAt>.4 and Blend==770 and string.find(t.path,'^thing/') and u1>=0 and u3<=1.0001 and v3<=1.0001 and x3>x1 and y3>y1,'depth only') Draws=Draws+1 Depths=(Depths or 0)+1 if Record then emit('Z',t.path,x1+CAMX,y1+CAMY,x3+CAMX,y3+CAMY,u1,v1,u3,v3,Anchor,cutAt) end Anchor=nil return end assert(cutAt==0) assert(MaskOff and Anchor,"no anchor") Draws=Draws+1 if string.find(t.path,'RB_haze') then assert(Blend==774 or Blend==1,'blend') else assert((Blend==1)==(string.find(t.path,'RB_floor')~=nil or string.find(t.path,'RB_trail')~=nil) and Blend~=774,'blend') end num(x1) num(y4) num(x3) num(y2) num(v4) assert(a>0 and a<=1.001 and r<=1.5,"colour") assert(u1>=-0.001 and u1<=1.001 and v3>=-0.001 and v3<=1.001,"uv")
 if Record then emit("Y",t.path,x1+CAMX,y1+CAMY,x2+CAMX,y2+CAMY,x3+CAMX,y3+CAMY,x4+CAMX,y4+CAMY,r,g,b,a,u1,v1,u2,v2,u3,v3,u4,v4,Anchor,Blend) end Anchor=nil end}
function getCameraOffX() return CAMX end function getCameraOffY() return CAMY end
function getPlayerScreenLeft() return 0 end function getPlayerScreenTop() return 0 end
function isoToScreenX(p,x,y,z) return ((x-y)*64-CAMX)/Zoom end function isoToScreenY(p,x,y,z) return ((x+y)*32-z*192-CAMY)/Zoom end
IsoZombieGiblets={new=function(c) assert(c) Carrier={removeFromWorld=function(s) s.out=true end,removeFromSquare=function() end} return Carrier end}
Zoom=1 function getCore() return {getZoom=function() return Zoom end,getScreenWidth=function() return 1920 end,getScreenHeight=function() return 1080 end} end
ColorInfo={new=function(r,g,b,a) return {r=r,g=g,b=b,a=a,set=function(s,r,g,b,a) s.r=r s.g=g s.b=b s.a=a end} end}
function renderIsoCircle(...) end
function getRenderer() return Renderer end
require "RealisticBlood/RB_Main"
RB=RealisticBlood
Actors={}
function run(seconds) local n=floor(seconds/tick+0.5)
 for i=1,n do for _,a in ipairs(Actors) do if a.vx then a.x=a.x+a.vx*tick a.y=a.y+a.vy*tick end end
  if not World.paused then fire("OnTick") end fire("OnTickEvenPaused") end end
function settle() for i=1,8 do fire("OnTick") for j=1,3 do fire("RenderOpaqueObjectsInWorld",0,1,1,0) end end end
function shot(name) settle() snap(name) end
function snap(name)
 openOut(name) Record=true
 for _,s in ipairs(World.stains) do emit("S",s.x,s.y,s.z,s.t) end
 for w in pairs(World.walls) do local d,x,y=string.match(w,'^(%a)(%d+),(%d+)') local c=type(World.cut)=='function' and World.cut(tonumber(x),tonumber(y),0) or World.cut==0 and 0 or World.cut if c~=3 and c~=(d=='N' and 1 or 2) then emit("W",w) end end
 for kk,q in pairs(squares) do for i,d in ipairs({'W','N'}) do local c=q:getPlayerCutawayFlag(0,1) if q['w'..d] and c~=3 and c~=(d=='N' and 1 or 2) then for _,p in ipairs(q['w'..d].at) do local t=p.spr.tex if p.alpha>0 then emit('V',t.path,t.r[1],t.r[2],t.r[3],t.r[4],(q.x-q.y)*64-64+t.ox,(q.x+q.y)*32-q.z*192-192+t.oy,p.alpha) end end end end end
 for _,s in ipairs(World.wallstains) do emit("P",s.flag,s.x,s.y) end
 for m,v in pairs(World.mat) do emit("M",m,v) end emit("F",World.snow and "Snow" or World.defaultMat) for t in pairs(World.solidObj) do emit("T",t,69) end for t in pairs(World.trees) do emit("R",t) end for t in pairs(World.fence) do emit("E",t) end
 for t,h in pairs(World.tables) do emit("T",t,h) end
 for _,a in ipairs(Actors) do if not a.gone then emit("A",a.class,a.x,a.y,a.z,a.angle,(a.floor or a.class=="body") and 1 or 0,a.front and 1 or 0) end end
 for key,l in pairs(World.edges) do local gl="-" for _,q in ipairs(l) do if q==KINDS.glass then gl="glass" elseif q==KINDS.broken then gl="broken" end end emit("K",key,l.kind,gl) end if World.roof then emit("Q",World.roof) end
 for kk,q in pairs(squares) do if q.fo then for n,i in ipairs(q.fo.at) do local t=i.spr.tex local L=q:getLightInfo(0) if i.alpha>0 then emit("X",t.path,t.r[1],t.r[2],t.r[3],t.r[4],q.x,q.y,q.z,i.sx,i.sy,1,1,1,i.alpha,LIGHT[1],LIGHT[2],LIGHT[3],i.spr:getProperties():has('FloorOverlay') and 0 or 1,t.w/t.r[3]) end end end end
 if World.tufts then for kk,q in pairs(squares) do if World.tufts(q.x,q.y) and q.z==0 then emit("U",q.x,q.y) end end end
 for kk,n in pairs(World.rugs) do local x,y,z=string.match(kk,'^(%d+),(%d+),(%d+)') emit("J",n,x,y,z) local q=squares[kk] if q and q.ro then for _,i in ipairs(q.ro.at) do local t=i.spr.tex if i.alpha>0 then emit("C",t.path,t.r[1],t.r[2],t.r[3],t.r[4],q.x,q.y,q.z,i.sx,i.sy,i.alpha,t.w/t.r[3],i.cling and 1 or 0,World.rugs[kk]) end end end end
 for kk,list in pairs(World.things) do local x,y,z=string.match(kk,'^(%d+),(%d+),(%d+)') for _,t in ipairs(list) do emit("H",t.name,x,y,z,t.how or "middle",t.alpha or 1,t.writes and 1 or 0,t.rise or t.top or 0,t.pic[3],t.pic[4]) for _,i in ipairs(t.obj and t.obj.at or {}) do local q=i.spr.tex if i.alpha>0 then emit("C",q.path,q.r[1],q.r[2],q.r[3],q.r[4],x,y,z,i.sx,i.sy,i.alpha,q.w/q.r[3],i.cling and 1 or 0,t.name) end end end end
 for _,l in pairs(World.edges) do for _,e in ipairs(l) do local t=e.thing if t then emit("H",t.name,t.x,t.y,t.z or 0,t.how or "north",t.alpha or 1,t.writes and 1 or 0,0,t.pic[3],t.pic[4]) end end end emit("G") fire("RenderOpaqueObjectsInWorld",0,1,1,0) emit("O") fire("OnPostRender") Record=false openOut("/dev/null") end
function die(z,delay,front) if not z.dead then z.dead=true fire("OnZombieDead",z) end run(delay or 1) z.floor=true run(0.5)
 local b=newChr("body",z.x+(z.shiftX or 0),z.y,z.angle+(z.turn or 0)) b.pose=z.pose b.z=z.z b.front=front b.fake=z.fake b.md={} for k2,v in pairs(z:getModData()) do b.md[k2]=v end z.gone=true
 table.insert(Actors,b) fire("OnDeadBodySpawn",b) return b end
function hit(p,z,w) fire("OnWeaponSwing",p,w) fire("OnWeaponHitCharacter",p,z,w,1) end
function clear() if RealisticBlood and RealisticBlood.Render and RealisticBlood.Render.rehearsals and not World.rehearse then RealisticBlood.Render.rehearsals=0 RealisticBlood.isLate=function() return false end end World.tufts=nil World.things={} World.translucent={} World.rugs={} World.house=nil World.walls={} World.tables={} World.mat={} World.defaultMat='Ceramic' World.solidObj={} World.trees={} World.fence={} World.edges={} World.roof=nil World.unloaded=nil World.vehicles={} World.snow=false World.cut=0 World.stains={} World.wallstains={} World.holes={} World.water={} World.stairs={} World.raining=false World.visible=true Actors={} squares={} fire("OnMainMenuEnter") fire("OnGameStart") end
function ALL(w) local t={} RB=RB or RealisticBlood if not RB then return t end RB.Store.each(w=="p",function(m) if w=="p" or (w=="f")==(m.axis~=nil) then t[#t+1]=m end end) return t end
function PART(k) local t={} for _,p in ipairs(RealisticBlood.Drops.air()) do if p.kind==k then t[#t+1]=p end end return t end

do local fake=nil function getFakeAttacker() if not fake then fake=newChr("IsoZombie",0,0,0) end return fake end end
if not isoToScreenX then function isoToScreenX(p,x,y,z) return (x-y)*64 end function isoToScreenY(p,x,y,z) return (x+y)*32-z*192 end end
