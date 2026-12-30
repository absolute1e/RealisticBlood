-- The settings of a player through an update. Runs with the real PZAPI/ModOptions.lua of the game, which is given before this script and is not in the repository.
-- First with an older version: every setting is changed, saved. Then with the new one (shots/up_opts_VERSION.lua given before): read back, all as the player left them. up.py does both.
local function split(s,by) local t,at={},1 while true do local i=string.find(s,by,at,true) if not i then t[#t+1]=string.sub(s,at) return t end t[#t+1]=string.sub(s,at,i-1) at=i+1 end end
luautils={split=split} function iter(l) return ipairs(l) end function getText(s) return s end
local written={} GameFile={MOD_OPTIONS={writer=function() return {write=function(_,s) written[#written+1]=string.gsub(s,"[\r\n]","") end,close=function() end} end,lines=function() return OPTS end}}
Events=setmetatable({},{__index=function(t,k) local e={Add=function() end} rawset(t,k,e) return e end})
require "RealisticBlood/RB_Core"
local R=RealisticBlood local O=PZAPI.ModOptions local mine=O.Dict.RealisticBlood
local function ok(n,c,...) print((c and "ok   " or "FAIL ")..n,...) end
local function now() local t={} for _,o in ipairs(mine.data) do if o.getValue then t[o.id]=tostring(o:getValue()) end end return t end
if not OPTS then
  local first=now() for _,o in ipairs(mine.data) do if o.type=="tickbox" then o.value=not o.value elseif o.type=="slider" then o.value=o.value==o.max and o.min or o.max elseif o.type=="combobox" then o.selected=o.selected%#o.values+1 end end
  O:save() openOut("shots/up_opts_"..R.VERSION..".lua") emit("OPTS={") for _,l in ipairs(written) do emit(string.format("%q,",l)) end emit("} WAS={") for k,v in pairs(first) do emit(k.."='"..v.."',") end emit("} FROM='"..R.VERSION.."'") openOut("/dev/null")
  print("written by",R.VERSION,#written) return
end
local fresh=now() local n,other=0,{} for k,v in pairs(WAS) do n=n+1 if fresh[k]~=v then other[#other+1]=k..": "..v.." -> "..tostring(fresh[k]) end end
ok("a new player gets the same settings as in "..FROM,#other==0,n,table.concat(other,", "))
ok("the debug counter and the marks of hits are off",R.debug()==false and fresh.debug=="false")
O:load() local got=now() local wrong={} local count=0
for _,l in ipairs(OPTS) do local p=split(l,"|") count=count+1 if got[p[3]]~=p[4] and tonumber(got[p[3]])~=tonumber(p[4]) or got[p[3]]==nil then wrong[#wrong+1]=p[3]..": "..p[4].." -> "..tostring(got[p[3]]) end end
ok("settings of "..FROM.." are kept in "..R.VERSION,#wrong==0 and count==n,count,table.concat(wrong,", "))
local extra={} for k in pairs(got) do if WAS[k]==nil then extra[#extra+1]=k end end print("     settings that are new:",#extra,table.concat(extra,", "))
