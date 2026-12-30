-- Counts what the mod costs. Off unless the debug option is on; then nothing here does more than one comparison.
-- On the screen: twice a second. In console.txt: every five seconds, and a line for each hit.
--
-- What is measured: the time the game's main thread spends in the code of this mod, for one frame of the world. The world is
-- drawn more often than the interface (which has a rate of its own, 60 a second by default), so frames are counted
-- by OnPostRender and never by an interface event. The time the graphics thread needs for the images is not in it;
-- the game's own figure for that thread is shown beside it.
-- The clock counts whole milliseconds, so a single frame is only known to 1 ms; the average over many frames is exact.
require "RealisticBlood/RB_Core"

local RB = RealisticBlood
local Meter = { on = false, quads = 0, bodies = 0 }
RB.Meter = Meter

local floor, max, min = math.floor, math.max, math.min

local SECTIONS = { "logic", "lists", "marks", "puddles", "bodies", "particles" }

local function newWindow()
    local w = { cost = {}, quads = {} }
    for i = 1, #SECTIONS do w.cost[SECTIONS[i]], w.quads[SECTIONS[i]] = 0, 0 end
    return w
end

local function restart(w, now)
    w.since, w.frames, w.bodies, w.worst, w.longest, w.lowest = now, 0, 0, 0, 0, 9999
    for i = 1, #SECTIONS do w.cost[SECTIONS[i]], w.quads[SECTIONS[i]] = 0, 0 end
end

local short, long = newWindow(), newWindow()   -- half a second for the screen, five seconds for the file
local clock, counted = 0, 0                    -- when the present section began, and the images drawn until then
local frameCost, lastFrame = 0, 0
local spent = {}        -- of this frame, by section
local lines = {}

---------------------------------------------------------------- measuring

function Meter.start()
    if Meter.on then clock, counted = getTimestampMs(), Meter.quads end
end

-- The part that has just been done, from the last start or lap until now.
function Meter.lap(section)
    if not Meter.on then return end
    local now = getTimestampMs()
    local t, q = now - clock, Meter.quads - counted
    clock, counted = now, Meter.quads
    frameCost = frameCost + t
    spent[section] = (spent[section] or 0) + t
    short.cost[section], long.cost[section] = short.cost[section] + t, long.cost[section] + t
    short.quads[section], long.quads[section] = short.quads[section] + q, long.quads[section] + q
end

---------------------------------------------------------------- hits

local watched = {}      -- hits of the last second

-- A shot or blow has just been answered. started: the clock before that.
function Meter.hit(weapon, distance, targets, pellets, started, before)
    local made = RB.Drops.made
    watched[#watched + 1] = {
        at = getTimestampMs(), took = getTimestampMs() - started, weapon = weapon, distance = distance, targets = targets, pellets = pellets,
        puff = made.puff - before.puff, thread = made.thread - before.thread, bit = made.bit - before.bit, flesh = made.flesh - before.flesh,
        marks = RB.Store.made, puddles = RB.Store.madePools, worst = 0, longest = 0,
    }
end

local snapshot = {}
function Meter.particlesMade()
    local made = RB.Drops.made
    snapshot.puff, snapshot.thread, snapshot.bit, snapshot.flesh = made.puff, made.thread, made.bit, made.flesh
    return snapshot
end

local function watchHits(now, cost, frame)
    for i = #watched, 1, -1 do
        local h = watched[i]
        if cost > h.worst then
            h.worst, h.parts = cost, ""
            for k = 1, #SECTIONS do
                if (spent[SECTIONS[k]] or 0) >= 1 then h.parts = h.parts .. " " .. SECTIONS[k] .. " " .. floor(spent[SECTIONS[k]]) end
            end
        end
        h.longest = max(h.longest, frame)
        if now - h.at >= 1000 then
            table.remove(watched, i)
            print(string.format("[RB] HIT %s from %.1f tiles, targets %s, pellets %s | particles %s (mist %s, threads %s, drops %s, flesh %s), made in %s ms", h.weapon,
                h.distance, floor(h.targets), floor(h.pellets), floor(h.puff + h.thread + h.bit + h.flesh), floor(h.puff), floor(h.thread), floor(h.bit),
                floor(h.flesh), floor(h.took))
                .. " | in the next second: marks " .. floor(RB.Store.made - h.marks) .. ", puddles " .. floor(RB.Store.madePools - h.puddles)
                .. ", worst frame of the mod " .. floor(h.worst) .. " ms (" .. (h.parts or "") .. " ), of the game " .. floor(h.longest) .. " ms")
        end
    end
end

---------------------------------------------------------------- who is around

local AROUND = 20       -- tiles
local zombies, corpses = 0, 0
local row, found = nil, 0

local function countZombies(px, py)
    local list, n = getCell():getZombieList(), 0
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if not z:isDead() and math.abs(z:getX() - px) < AROUND and math.abs(z:getY() - py) < AROUND then n = n + 1 end
    end
    zombies = n
end

-- Bodies are only listed by the squares they lie on. One row of squares is looked at in a frame, or this would be felt.
local function countCorpses(px, py, pz)
    if not row then return end
    local y = floor(py) + row
    for x = floor(px) - AROUND, floor(px) + AROUND do
        local square = getCell():getGridSquare(x, y, pz)
        if square then
            local objects = square:getStaticMovingObjects()
            for i = 0, objects:size() - 1 do
                if instanceof(objects:get(i), "IsoDeadBody") then found = found + 1 end
            end
        end
    end
    row = row + 1
    if row > AROUND then row, corpses, found = nil, found, 0 end
end

---------------------------------------------------------------- report

local function total(w)
    local t, q = 0, 0
    for i = 1, #SECTIONS do t, q = t + w.cost[SECTIONS[i]], q + w.quads[SECTIONS[i]] end
    return t, q
end

local function describe(w, now)
    local n = max(1, w.frames)
    local time, quads = total(w)
    local c, q = w.cost, w.quads
    local p, live, visible = RB.Drops.counts()
    local fps = w.frames * 1000 / max(1, now - w.since)
    lines[1] = string.format("Realistic Blood %s | quality %s, effects %s%% | FPS average %.0f, lowest %.0f, longest frame of the game %s ms", RB.VERSION,
        RB.qualityName(), floor(RB.load * 100), fps, min(fps, w.lowest), floor(w.longest))
    lines[2] = string.format("mod, ms per frame: %.2f of %.2f, worst frame %s | logic %.2f, lists %.2f, marks %.2f, puddles %.2f, bodies %.2f, particles %.2f",
        time / n, (now - w.since) / n, floor(w.worst), c.logic / n, c.lists / n, c.marks / n, c.puddles / n, c.bodies / n, c.particles / n)
    lines[3] = string.format("draw calls per frame: %.0f | marks %.0f, puddles %.0f, particles %.0f | bodies drawn again %.0f | pieces that are part of the floor %s", quads / n, q.marks / n,
        q.puddles / n, q.particles / n, w.bodies / n, floor(RB.Floor.count))
    lines[4] = string.format("particles %s (threads %s, mist %s), limit %s | marks %s of %s, puddles %s, changing %s, map chunks on screen %s", floor(p.all),
        floor(p.thread), floor(p.puff), floor(RB.limits().active), floor(RB.Store.count(false)), floor(RB.MOST_MARKS), floor(RB.Store.count(true)),
        floor(live), floor(visible))
    lines[5] = string.format("since the game was loaded: marks made %s, removed by the limit %s, particles refused %s | around: zombies %s, bodies %s | game: main thread %s ms, graphics thread %s ms",
        floor(RB.Store.made), floor(RB.Store.trimmed), floor(RB.Drops.refused), floor(zombies), floor(corpses), floor(getCPUTime()), floor(getGPUTime()))
    return fps
end

-- Once for each frame of the world, after everything of the mod is drawn.
function Meter.frame()
    if not Meter.on then
        Meter.quads, Meter.bodies = 0, 0
        if RB.debug() then
            local now = getTimestampMs()
            Meter.on, lastFrame, frameCost = true, now, 0
            restart(short, now)
            restart(long, now)
        end
        return
    end
    local now = getTimestampMs()
    local frame = now - lastFrame
    lastFrame = now
    for i = 1, 2 do
        local w = i == 1 and short or long
        w.frames, w.bodies = w.frames + 1, w.bodies + Meter.bodies
        w.worst, w.longest = max(w.worst, frameCost), max(w.longest, frame)
    end
    watchHits(now, frameCost, frame)
    Meter.quads, Meter.bodies, frameCost = 0, 0, 0
    for k = 1, #SECTIONS do spent[SECTIONS[k]] = 0 end
    local player = getPlayer()
    if player then countCorpses(player:getX(), player:getY(), floor(player:getZ() + 0.01)) end
    if now - long.since >= 5000 then
        -- the numbers of the screen come back with its next half second
        describe(long, now)
        for i = 1, #lines do print("[RB] " .. lines[i]) end
        restart(long, now)
        if player then countZombies(player:getX(), player:getY()) end
        row, found = -AROUND, 0
        if not RB.debug() then
            Meter.on = false
            for i = #watched, 1, -1 do watched[i] = nil end
            return
        end
    end
    if now - short.since >= 500 then
        local fps = describe(short, now)
        long.lowest = min(long.lowest, fps)
        restart(short, now)
    end
end

-- With every drawing of the interface.
function Meter.show()
    if not Meter.on then return end
    local text = getTextManager()
    for i = 1, #lines do text:DrawString(UIFont.Small, 80, 80 + i * 18, lines[i], 1, 1, 1, 1) end
    -- beside the mark of a wound: the part that was hit, the bone its place was taken from, and the pose of the body
    local zoom = getCore():getZoom(0)
    for i = 1, #RB.Effects.shown do
        local h = RB.Effects.shown[i]
        if h.name and RB.now - h.at < (h.note and 6 or 4) then
            text:DrawString(UIFont.Small, (isoToScreenX(0, h.x, h.y, h.z)) + 10 / zoom, isoToScreenY(0, h.x, h.y, h.z) - 8, h.name, 1, 1, 0, 1)
        end
    end
end

function Meter.reset()
    Meter.on = false
    zombies, corpses, row = 0, 0, nil
    for i = #watched, 1, -1 do watched[i] = nil end
end
