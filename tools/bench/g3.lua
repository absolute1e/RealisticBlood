-- How much blood a shot makes, on average and how far apart the shots are: TASK_FIX4 items В and Г. Compare versions with MOD=...
-- A row: how it was shot | effects | mist, threads, drops, flesh | marks of each kind | area of the marks in tiles | spread of the area (sd / mean)
local R=RealisticBlood setTick(1/60) local W,Pi=weapon("none",2,true,true),weapon("none",1,true,false) local N=ROUNDS or 150
local n=0 local h=R.Effects.hit R.Effects.hit=function(...) n=n+1 return h(...) end
local function row(name,w,pellets,dies,dist,part)
 local sum={hits=0,puff=0,thread=0,bit=0,flesh=0,burst=0,spray=0,speck=0,small=0,area=0,sq=0}
 seed(11) for _=1,9 do ZombRand(9) end for i=1,N do clear() run(.05) n=0 local z=newChr("IsoZombie",100.5,100.5,0) table.insert(Actors,z) z.reaction=part or "ShotChest" Player.x=100.5+dist Player.y=100.5 Player.angle=math.pi
  local made={} for k,v in pairs(R.Drops.made) do made[k]=v end
  for k=1,pellets do fire("OnWeaponHitCharacter",Player,z,w,1) if k==dies then z.dead=true fire("OnZombieDead",z) end end run(1.5)
  sum.hits=sum.hits+n for k,v in pairs(made) do sum[k]=sum[k]+R.Drops.made[k]-v end local area=0
  R.Store.each(false,function(m) if m.turned and not m.axis then local k=m.turned if sum[k]==nil then k="small" end sum[k]=sum[k]+1 area=area+m.along*m.across*math.pi end end) sum.area=sum.area+area sum.sq=sum.sq+area*area end
 local a=sum.area/N print(string.format("%-34s| %.2f | %4.1f %5.1f %5.1f %4.1f | burst %4.1f spray %4.1f speck %4.1f small %5.1f | area %5.2f | spread %.2f",name,sum.hits/N,sum.puff/N,sum.thread/N,sum.bit/N,sum.flesh/N,sum.burst/N,sum.spray/N,sum.speck/N,sum.small/N,a,math.sqrt(math.max(0,sum.sq/N-a*a))/a)) return a end
row("shotgun 2 tiles, dies of pellet 1",W,9,1,2) row("shotgun 2 tiles, dies of pellet 2",W,9,2,2) row("shotgun 2 tiles, dies of pellet 5",W,8,5,2) row("shotgun 2 tiles, lives",W,9,0,2) row("shotgun 2 tiles, dies of the last",W,9,9,2)
row("shotgun 6 tiles, 4 pellets, lives",W,4,0,6) row("shotgun 6 tiles, 4 pellets, dies 2",W,4,2,6) row("shotgun head, dies of pellet 1",W,9,1,2,"ShotHeadFwd") row("pistol, dies",Pi,1,1,3) row("pistol head, dies",Pi,1,1,3,"ShotHeadFwd")
