PICS={fixtures_counters_01_32={125,118,1,136},fixtures_counters_01_33={103,119,0,136},fixtures_counters_01_34={101,131,2,124},fixtures_counters_01_35={102,120,2,125},fixtures_counters_01_36={122,117,2,127},fixtures_counters_01_37={103,119,21,126},fixtures_counters_01_38={103,129,21,126},fixtures_counters_01_39={102,119,24,136},fixtures_doors_01_2={55,181,54,43},fixtures_doors_01_3={54,181,18,43},fixtures_doors_01_18={55,181,54,43},fixtures_doors_01_19={55,181,18,43},furniture_bedding_01_8={123,114,5,139},furniture_bedding_01_9={121,153,2,102},furniture_bedding_01_10={121,153,3,102},furniture_bedding_01_11={121,114,0,139},furniture_seating_indoor_01_0={107,105,17,148},furniture_seating_indoor_01_1={112,113,2,135},furniture_seating_indoor_01_2={117,112,11,135},furniture_seating_indoor_01_3={109,105,0,147},furniture_seating_indoor_01_8={123,119,5,134},furniture_seating_indoor_01_9={118,117,2,136},furniture_seating_indoor_02_0={72,118,28,129},furniture_seating_indoor_02_1={72,117,31,128},furniture_seating_indoor_02_2={72,102,28,142},furniture_storage_01_48={86,109,28,132},furniture_storage_01_49={86,109,12,132},furniture_tables_high_01_0={119,122,7,133},furniture_tables_high_01_1={118,118,0,131},furniture_tables_high_01_16={125,119,1,135},furniture_tables_low_01_0={105,83,18,165},furniture_tables_low_01_1={102,84,8,169}}
-- Blood on furniture. An ordinary door near the wound (test N: a red error of the game with every hit in a house). What lands on tables, chairs, beds hangs on them, fades with them, goes with them, and is
-- there again after loading. Pictures shots/fu_<version>_<n>.txt for fu.py.
local R=RealisticBlood setTick(1/60) local tag=string.match(R.VERSION,"test (%u)") or "P" local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local errors=0 local say=print print=function(a,...) if string.find(tostring(a),"could not",1,true) then errors=errors+1 if errors==1 then say("     "..tostring(a)) end end return say(a,...) end
local bat,gun=weapon("blunt",1.4,false),weapon("none",2,true,true) gun.both=true
local function T(name,o) o=o or {} o.name=name o.pic=PICS[name] assert(o.pic,name) return o end
local function put(x,y,name,o) local t=T(name,o) thing(x,y,0,t) return t end
local function fr(n) for i=1,n do fire("OnTick") fire("RenderOpaqueObjectsInWorld",0,1,1,0) fire("OnPostRender") end end
local H={solidtrans=true}
FURNITURE={ {"table",function() put(100,100,"furniture_tables_high_01_16",{flags=H,props={IsTable=""}}) end},{"long",function() put(100,100,"furniture_tables_high_01_0",{flags=H,props={IsTable=""}}) put(101,100,"furniture_tables_high_01_1",{flags=H,props={IsTable=""}}) end},
 {"chair",function() put(100,100,"furniture_seating_indoor_02_1",{flags={bed=true}}) end},{"armchair",function() put(100,100,"furniture_seating_indoor_01_8",{flags=H}) end},{"couch",function() put(100,100,"furniture_seating_indoor_01_0",{flags=H}) put(101,100,"furniture_seating_indoor_01_1",{flags=H}) end},
 {"drawers",function() put(100,100,"furniture_storage_01_48",{flags=H,props={IsTable=""}}) end},{"bed",function() put(100,100,"furniture_bedding_01_10",{flags=H}) put(101,100,"furniture_bedding_01_11",{flags=H}) end},
 {"counter",function() for x=100,102 do put(x,100,"fixtures_counters_01_37",{flags=H,props={IsTable=""}}) end end},{"lowtable",function() put(100,100,"furniture_tables_low_01_1",{flags=H,props={IsTable=""}}) put(100,101,"furniture_tables_low_01_0",{flags=H,props={IsTable=""}}) end}}
local function things() local l={} for k,list in pairs(World.things) do for _,t in ipairs(list) do l[#l+1]=t end end return l end
local function hung(all) local n=0 for _,t in ipairs(things()) do for _,i in ipairs(t.obj and t.obj.at or {}) do if i.alpha>0 or all then n=n+1 end end end return n end
local function onThem() local n=0 R.Store.each(false,function(m) if m.height then n=n+1 end end) return n end
local function scene(k,sd,w,n) seed(sd) clear() World.defaultMat="Wood" FURNITURE[k][2]() run(.3) local z=newChr("IsoZombie",99.3,100.6,.3) z.pose="stands" table.insert(Actors,z) for i=1,n or 1 do Player.x=98.1 Player.y=100.7 z.reaction=w==gun and "ShotChest" or "" fire("OnWeaponHitCharacter",Player,z,w,1) fr(70) end z.gone=true Player.x=112 Player.y=112 return z end
-- 1. a door
do clear() World.defaultMat="Wood" run(.2) local before=errors World.edges["N100,100,0"]={{class="IsoDoor",door=true,open=false,thing=T("fixtures_doors_01_2",{x=100,y=100}),flags={}}} World.edges["N100,100,0"].kind="thing"
 local z=newChr("IsoZombie",100.4,101.3,1) z.pose="stands" table.insert(Actors,z) Player.x=99.3 Player.y=101.4 for i=1,6 do fire("OnWeaponHitCharacter",Player,z,bat,1) fr(60) end ok("no error beside an ordinary door",errors==before,errors-before) end
-- 2. all furniture
local none={} for k,f in ipairs(FURNITURE) do scene(k,40+k,gun,2) local a=hung() snap("shots/fu_"..tag.."_"..f[1]..".txt") if a==0 or a>40 then none[#none+1]=f[1].." "..a end say(string.format("     %-9s pictures on it %d, marks %d",f[1],a,onThem())) end ok("blood stays on every kind of furniture",#none==0,table.concat(none,", "))
do local n=0 for sd=1,6 do scene(1,sd*31,bat,4) n=n+onThem() end ok("and from a bat",n>=6,n) end
if R.Floor.watch then
 -- 3. it fades with the furniture
 scene(1,41,gun,2) local t=things()[1] local function strongest() local a=0 for _,i in ipairs(t.obj.at) do a=math.max(a,i.alpha) end return a end local full=strongest() t.alpha=.4 fr(3) local faint=strongest() t.alpha=1 fr(3) ok("it fades with the furniture",math.abs(faint-full*.4)<.02 and strongest()==full,string.format("%.2f, %.2f, %.2f",full,faint,strongest()))
 -- 4. saved and loaded
 local function reload() fire("OnSave") local w,tr,th=World.defaultMat,World.translucent,World.things for _,x in pairs(th) do for _,q in ipairs(x) do q.obj=nil end end fire("OnMainMenuEnter") fire("OnGameStart") fr(200) end
 local a,b=onThem(),hung() reload() ok("after loading it is there again",onThem()==a and math.abs(hung()-b)<=3,a,onThem(),"pictures",b,hung())
 -- 5. taken away, and never back
 local before=R.Floor.count World.things["100,100,0"]={} fr(20) ok("the table was taken away, its blood too",onThem()==0,onThem()) put(100,100,"furniture_tables_high_01_16",{flags=H,props={IsTable=""}}) reload() ok("and does not come to a new table",onThem()==0 and hung(true)==0) for q in pairs(ModData.getOrCreate("RealisticBlood")) do ModData.getOrCreate("RealisticBlood")[q]=nil end
 -- 6. saved, and gone before it is loaded
 scene(3,43,gun,2) fire("OnSave") World.things={} fire("OnMainMenuEnter") fire("OnGameStart") fr(200) ok("gone before loading: nothing hangs in the air",onThem()==0,onThem()) for q in pairs(ModData.getOrCreate("RealisticBlood")) do ModData.getOrCreate("RealisticBlood")[q]=nil end
 -- 7. a fight beside a table: not more than so many on it
 scene(1,47,gun,30) local n={} for _,t in ipairs(things()) do for _,i in ipairs(t.obj.at) do n[#n+1]=i end end ok("not too much on one table",onThem()<=14 and hung()<=42,hung(),"marks",onThem())
 -- 8. a thing nobody has measured: the blood falls to the floor, without errors
 clear() World.defaultMat="Wood" run(.2) PICS.mod_table_01_0={120,120,4,130} put(100,100,"mod_table_01_0",{flags=H,props={IsTable=""},top=30}) errors=0 local z=newChr("IsoZombie",99.3,100.6,.3) z.pose="stands" table.insert(Actors,z) for i=1,4 do Player.x=98.1 Player.y=100.7 z.reaction="ShotChest" fire("OnWeaponHitCharacter",Player,z,gun,1) fr(60) end ok("furniture of another mod: on the floor, no errors",errors==0 and onThem()==0 and R.Store.count(false)>20,errors,onThem(),R.Store.count(false))
end