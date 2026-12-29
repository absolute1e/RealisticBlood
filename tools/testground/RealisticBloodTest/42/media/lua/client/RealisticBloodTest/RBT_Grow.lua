-- Writes down how long every puddle grew, by the weapon and the wound, and whether the counter of the blood mod is on. It only looks: nothing of the blood mod is changed by it.
require "RealisticBloodTest/RBT_Test"

local T = RealisticBloodTest
local weapons, watched, number, counter = {}, {}, 0, nil

local function note(zombie, death)
    number = number + 1
    watched[#watched + 1] = { n = number, death = death, weapon = weapons[zombie] or "no weapon", died = RealisticBlood.now }
    weapons[zombie] = nil
end

-- The blood mod tells its own part "Corpses" of each death that may bleed. It is listened to there.
local listening = nil
local function listen()
    local R = RealisticBlood
    if not R or not R.Corpses or not R.Corpses.died or listening == R.Corpses then return end
    listening = R.Corpses
    local died = R.Corpses.died
    R.Corpses.died = function(zombie, death)
        died(zombie, death)
        if T.active() then pcall(note, zombie, death) end
    end
end

-- True while there is more to come.
local function look(w)
    local R, d = RealisticBlood, w.death
    local p = d.pool
    if not p then
        if d.bledAt then T.log(string.format("PUDDLE %d none, only blots | weapon %s | wound %s, %s", w.n, w.weapon, tostring(d.class), tostring(d.part))) end
        return not d.bledAt and R.now - w.died < 600
    end
    if not w.from then
        w.from, w.planned = p.born, p.grow
        T.log(string.format("PUDDLE %d begins %.1f s after death | weapon %s | wound %s, %s | planned %.0f s | size %.2f", w.n, p.born - w.died, w.weapon, tostring(d.class), tostring(d.part), p.grow, p.scale))
    end
    if p.gone then
        T.log(string.format("PUDDLE %d taken away after %.0f s", w.n, R.now - w.from))
        return false
    end
    if R.now < p.born + p.grow and not (R.Pools.grows and not R.Pools.grows(p)) then return true end
    T.log(string.format("PUDDLE %d %s after %.1f s of planned %.0f | weapon %s | wound %s, %s", w.n, p.full and "stopped at frame " .. p.full .. " of 14" or "whole", R.now - w.from, w.planned, w.weapon,
        tostring(d.class), tostring(d.part)))
    return false
end

local ticks = 0
local function onTick()
    if not T.active() or not RealisticBlood then return end
    ticks = ticks + 1
    if ticks % 6 == 0 then
        local n, count = 0, #watched
        for i = 1, count do
            local fine, more = pcall(look, watched[i])
            if fine and more then
                n = n + 1
                watched[n] = watched[i]
            end
        end
        for i = count, n + 1, -1 do watched[i] = nil end
    end
    if ticks % 120 == 0 and RealisticBlood.debug then
        local on = RealisticBlood.debug() == true
        if on ~= counter then
            counter = on
            T.log("COUNTER " .. (on and "on" or "OFF"))
        end
    end
end

Events.OnGameStart.Add(function()
    weapons, watched, counter = {}, {}, nil
    if T.active() then listen() end
end)
Events.OnWeaponHitCharacter.Add(function(attacker, target, weapon)
    if T.active() and weapon and instanceof(target, "IsoZombie") then weapons[target] = weapon:getFullType() end
end)
Events.OnTick.Add(onTick)