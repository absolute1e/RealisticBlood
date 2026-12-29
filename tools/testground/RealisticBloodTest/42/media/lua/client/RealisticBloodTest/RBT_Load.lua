-- "Load": puts the same blood on the wall by itself, waits a minute and writes down which frames were long and in which part of the blood mod. Nobody has to do anything.
-- It works with every version of the blood mod since test H, whose code is not touched: its counter is only listened to while this runs.
-- Beside it a control runs in each frame: a piece of plain Lua that has nothing to do with blood and takes about a millisecond. If long frames fall on it as often as on the
-- mod (counted by the time each of them takes), then Java or the computer stood still, and not the mod.
require "RealisticBloodTest/RBT_Test"

local T = RealisticBloodTest
local floor, max, min = math.floor, math.max, math.min
local function now() return getTimestampMs() end

local EMPTY, SHOTS, EVERY, LOOK, AFTER = 15, 15, 500, 60, 10     -- seconds before, shots, milliseconds between them, seconds to look at it, seconds when it is clean again
local LONG = 20              -- milliseconds: such a frame gets a line of its own
local MOST_LINES = 400
local BARE = 60              -- seconds of the empty wall when the blood mod is switched off: nothing else is possible then
local BLOCK = 5              -- seconds, for the lines in between

local SECTIONS = { "logic", "lists", "marks", "puddles", "bodies", "particles" }
local load = nil             -- the run that is on

---------------------------------------------------------------- always the same blood

-- The blood mod asks these three functions for chance. While the blood is made they give the same row of numbers each time. (The shapes of the pictures it asks of the game
-- itself, so that two runs are alike to some per cent, not to the last drop.)
local kept = nil
local seed = 1
local function roll()
    seed = seed * 16807 % 2147483647
    return seed / 2147483647
end

local function sameChance(on)
    local RB = RealisticBlood
    if on and not kept then
        kept = { rnd = RB.rnd, chance = RB.chance, bell = RB.bell }
        seed = 20261229
        RB.rnd = function(a, b) return a + (b - a) * roll() end
        RB.chance = function(p) return roll() < p end
        RB.bell = function() return (roll() + roll() + roll()) * 2 / 3 - 1 end
    elseif not on and kept then
        RB.rnd, RB.chance, RB.bell = kept.rnd, kept.chance, kept.bell
        kept = nil
    end
end

-- A shot at the wall from close by, as if somebody had stood there: wall, floor and air, like in the game.
local function shoot(p, i)
    local RB = RealisticBlood
    local gun = i % 2 == 0
    local x, y = p.x + 2.5 + (i * 37 % 70) / 10, p.y + 3.1
    RB.Effects.hit(gun and "shotgun" or "bullet", x, y, 0.5, 0, -1, 0.1, 0.5,
        { tile = RB.tile(floor(x), floor(y), 0), chr = getPlayer(), zone = "head", power = 1, near = gun and 1 or 0 })
end

---------------------------------------------------------------- listening to the counter of the mod

local clock = 0
local spent = {}
local quads = 0
local heard = nil

local function listen(on)
    local M = RealisticBlood and RealisticBlood.Meter
    if on and not heard then
        heard = { start = M.start, lap = M.lap, frame = M.frame }
        M.start = function()
            clock = now()
            return heard.start()
        end
        M.lap = function(section)
            local t = now()
            spent[section] = (spent[section] or 0) + t - clock
            clock = t
            return heard.lap(section)
        end
        -- it sets its number of calls back to nothing here
        M.frame = function()
            quads = M.quads or 0
            return heard.frame()
        end
    elseif not on and heard then
        M.start, M.lap, M.frame = heard.start, heard.lap, heard.frame
        heard = nil
    end
end

---------------------------------------------------------------- the control

local rounds = 200
local bag = {}
local function control()
    local sum = 0
    for i = 1, rounds do
        local k = i % 40
        bag[k] = { x = i, y = i * 0.5, f = { i, k } }
        local o = bag[(k * 7) % 40] or bag[k]
        sum = (sum + o.x * 0.3 + math.sin(i) + o.f[1]) % 1000
    end
    return sum
end

-- So many rounds that it takes about a millisecond on this machine.
local function weigh()
    rounds = 2000
    for _ = 1, 30 do control() end
    local t, n = now(), 0
    while now() - t < 200 and n < 400 do
        control()
        n = n + 1
    end
    rounds = max(50, min(6000, floor(2000 * n / max(1, now() - t))))
end

---------------------------------------------------------------- counting

local function newCount(name)
    local c = { name = name, frames = 0, time = 0, worst = 0, mod = 0, modWorst = 0, modText = "", control = 0, controlWorst = 0, over5 = 0, over20 = 0, calls = 0, at = now(),
        long = { mod = 0, control = 0, rest = 0 } }
    return c
end

local function text(parts)
    local s = ""
    for i = 1, #SECTIONS do
        local v = parts[SECTIONS[i]] or 0
        if v >= 1 then s = s .. " " .. SECTIONS[i] .. " " .. floor(v) end
    end
    return s == "" and " less than 1 each" or s
end

local function add(c, frame, mod, parts, probe, calls)
    c.frames, c.time, c.worst, c.mod, c.control, c.calls = c.frames + 1, c.time + frame, max(c.worst, frame), c.mod + mod, c.control + probe, c.calls + calls
    if mod > c.modWorst then c.modWorst, c.modText = mod, text(parts) end
    c.controlWorst = max(c.controlWorst, probe)
    if mod > 5 then c.over5 = c.over5 + 1 end
    if frame >= LONG then
        c.over20 = c.over20 + 1
        -- where most of the lost time went
        local rest = frame - mod - probe
        local where = mod >= probe and mod >= rest and "mod" or probe >= rest and "control" or "rest"
        c.long[where] = c.long[where] + 1
    end
end

local function tell(c)
    if c.frames == 0 then return end
    T.log(string.format("LOAD %s | frames %d, FPS %.0f, longest %d ms | mod %.2f ms a frame, worst %d (%s ), over 5 ms: %d | control %.2f ms, worst %d | rest of the game %.2f ms | calls %.0f | frames over %d ms: %d, most of it in the mod %d, the control %d, the game %d",
        c.name, c.frames, c.frames * 1000 / max(1, c.time), c.worst, c.mod / c.frames, c.modWorst, c.modText, c.over5, c.control / c.frames, c.controlWorst,
        (c.time - c.mod - c.control) / c.frames, c.calls / c.frames, LONG, c.over20, c.long.mod, c.long.control, c.long.rest))
end

---------------------------------------------------------------- the run

local function phase(name)
    if load.whole then
        tell(load.block)
        load.whole.name = load.whole.name .. ", ALL"
        tell(load.whole)
    end
    -- the long frames, only now: writing takes time itself
    for i = 1, #load.lines do T.log(load.lines[i]) end
    load.lines = {}
    load.name, load.since, load.blocks = name, now(), 0
    load.whole, load.block = newCount(name), newCount(name .. " 0-" .. BLOCK .. " s")
end

function T.stopLoad(why)
    if not load then return end
    sameChance(false)
    listen(false)
    load = nil
    T.log("LOAD " .. why)
end

-- probe: false leaves the control out, then only the time of the whole frame is measured.
function T.startLoad(probe)
    local RB = RealisticBlood
    local bare = not RB
    if not bare and not (RB.Effects and RB.Effects.hit and RB.Meter and RB.Meter.lap and RB.tile) then return T.say("LoadNoMod") end
    T.stopLoad("begins anew")
    T.stopSeries()
    T.clear()
    local plot = nil
    for _, p in ipairs(T.plots) do if p.id == "wall" then plot = p end end
    T.go(plot)
    if probe == false then rounds = 0 else weigh() end
    load = { plot = plot, shots = 0, lines = {}, count = 0, last = nil, began = now(), bare = bare, plain = probe == false }
    if not bare then listen(true) end
    T.log(string.format("LOAD begins | blood mod %s | mode %s | clock %.0f | control %d rounds", T.bloodVersion(), T.mode(), now(), rounds))
    phase("empty wall")
end

-- What is written on the screen while it runs.
function T.loadText()
    if not load then return nil end
    local all = load.bare and BARE or EMPTY + SHOTS * EVERY / 1000 + LOOK + AFTER
    return T.text("Load", tostring(max(0, floor(all - (now() - load.began) / 1000))))
end

local function step()
    local gone = (now() - load.since) / 1000
    if load.bare then
        if gone >= BARE then
            phase("end")
            T.stopLoad("done")
            T.say("LoadDone")
        end
    elseif load.name == "empty wall" then
        if gone >= EMPTY then
            sameChance(true)
            phase("shots")
        end
    elseif load.name == "shots" then
        if load.shots < SHOTS and gone * 1000 >= load.shots * EVERY then
            load.shots = load.shots + 1
            shoot(load.plot, load.shots)
        elseif load.shots >= SHOTS and gone * 1000 >= SHOTS * EVERY then phase("bloody wall") end
    elseif load.name == "bloody wall" then
        if kept and gone > 8 then sameChance(false) end       -- all runs have begun
        if gone >= LOOK then
            phase("clean again")
            T.cleanMod()
        end
    elseif gone >= AFTER then
        phase("end")
        T.stopLoad("done")
        T.say("LoadDone")
    end
end

-- Once a frame, after the blood mod has drawn everything.
Events.OnPostRender.Add(function()
    if not load then return end
    if not T.active() or not getPlayer() then return T.stopLoad("ended early") end
    local t = now()
    if isGamePaused() then
        load.last = nil
        return
    end
    local parts, mod = spent, 0
    for i = 1, #SECTIONS do mod = mod + (parts[SECTIONS[i]] or 0) end
    -- the time of the frame that has just ended is from the end of the last one to now
    if load.last then
        local frame, calls = t - load.last, quads
        add(load.whole, frame, mod, parts, load.probe or 0, calls)
        add(load.block, frame, mod, parts, load.probe or 0, calls)
        if frame >= LONG and load.count < MOST_LINES then
            load.count = load.count + 1
            load.lines[#load.lines + 1] = string.format("LOAD LONG FRAME clock %.0f, %s +%.1f s: %d ms, mod %d (%s ), control %d", t, load.name, (t - load.since) / 1000, frame, mod, text(parts), load.probe or 0)
        end
        if t - load.block.at >= BLOCK * 1000 then
            tell(load.block)
            load.blocks = load.blocks + 1
            load.block = newCount(load.name .. " " .. load.blocks * BLOCK .. "-" .. (load.blocks + 1) * BLOCK .. " s")
        end
    end
    for i = 1, #SECTIONS do spent[SECTIONS[i]] = 0 end
    load.last = t
    if not load.plain then
        local a = now()
        control()
        load.probe = now() - a
    end
    step()
end)

return T
