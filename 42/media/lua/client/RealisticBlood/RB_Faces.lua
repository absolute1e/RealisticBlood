-- Blood on upright surfaces: walls, doors, windows, fences, furniture, tree trunks. What hits them leaves an
-- uneven splash; now and then a thin run creeps down from its middle some time later.
require "RealisticBlood/RB_Pools"

local RB = RealisticBlood
local Shapes = RB.Shapes
local Faces = {}
RB.Faces = Faces

local min, max, floor, abs = math.min, math.max, math.floor, math.abs
local PI = math.pi

local MOST_RUNNING = 24
local LONGEST_RUN = 0.55     -- floor levels

local marks = {}
local running = 0
local tidyTimer = 0

Faces.marks = function() return marks end
Faces.running = function() return running end

local function listOf(tile, axis)
    local key = axis == 1 and "faceE" or "faceS"
    local list = tile[key]
    if not list then
        list = {}
        tile[key] = list
    end
    return list
end

local function store(m)
    m.added = RB.now
    marks[#marks + 1] = m
    local list = listOf(m.tile, m.axis)
    list[#list + 1] = m
    return m
end

local function newMark(hit, kind, along, across, small)
    local m = {
        tile = hit.tile, axis = hit.axis, x = hit.x, y = hit.y, z = hit.z, u = hit.axis == 1 and hit.y or hit.x,
        bottom = hit.bottom, top = hit.top, from = hit.from, to = hit.to, wall = hit.wall, rough = hit.rough,
        kind = kind, along = along, across = across, angle = hit.angle or RB.rnd(-PI, PI), flip = RB.chance(0.5) and 1 or -1,
        born = hit.born, chr = hit.chr, alpha = hit.rough and 0.85 or 1,
    }
    RB.setTimes(m, small)
    return m
end

-- A thin run below a point of a face. volume decides how far it gets.
local function addRun(hit, volume, delay)
    local m = newMark(hit, "run", RB.rnd(0.022, 0.034), 0, false)
    m.angle, m.look = 0, Shapes.pick(Shapes.sheets.run)
    m.volume, m.len, m.run, m.wait0 = volume, 0, true, delay
    m.seed, m.hang, m.drip = RB.rnd(0, 100), hit.hang, hit.drip
    m.appear = 0.01
    store(m)
end

-- Only two directions of faces can be seen from the camera: those looking east (axis 1, x is fixed)
-- and those looking south (axis 2, y is fixed).
-- hit: tile, axis, x, y, z, bottom and top, from and to (ends of the face), wall (true for a wall of the
-- tile), rough, drip (falls off at the bottom), hang (runs stop at the bottom), born, chr (if set, the
-- mark only comes when this character is dead by then), angle.

-- A single drop. volume: blood that may run down.
function Faces.drop(hit, size, volume)
    local list = listOf(hit.tile, hit.axis)
    local u = hit.axis == 1 and hit.y or hit.x
    -- Blood that lands on a run or right above it feeds that run.
    for i = 1, #list do
        local m = list[i]
        if m.run and abs(m.u - u) < 0.04 and hit.z > m.z - m.len and hit.z - m.z < 0.12 then
            m.volume = min(0.2, m.volume + volume)
            return
        end
    end
    if #list > 24 then return end
    local long = hit.angle ~= nil
    local m = newMark(hit, "spot", size * (long and 0.17 or 0.13), size * 0.13, true)
    m.look = long and Shapes.pick(Shapes.sheets.spot, 8, 15) or Shapes.pick(Shapes.sheets.spot, 0, 7)
    store(m)
    if volume > 0.03 and running < MOST_RUNNING and RB.chance(0.35) then addRun(hit, volume * 0.6, RB.rnd(0.3, 1.5)) end
end

-- The mark of a whole splash: dark middle, pale halo, blots and dots. size: width in tiles.
function Faces.splash(hit, size)
    if #listOf(hit.tile, hit.axis) > 30 then return end
    local m = newMark(hit, "wall", size / 2, size / 2 * RB.rnd(0.85, 1.1), false)
    m.look = Shapes.pick(Shapes.sheets.wall)
    store(m)
    local runs = RB.chance(0.75) and 1 + ZombRand(size > 0.4 and 3 or 2) or 0
    for _ = 1, runs do
        if running < MOST_RUNNING then
            local shift = RB.bell() * size * 0.2
            local start = { tile = hit.tile, axis = hit.axis, x = hit.axis == 1 and hit.x or hit.x + shift, y = hit.axis == 1 and hit.y + shift or hit.y,
                z = hit.z - RB.rnd(0, size * 0.06), bottom = hit.bottom, top = hit.top, from = hit.from, to = hit.to, wall = hit.wall,
                rough = hit.rough, hang = hit.hang, drip = hit.drip, born = hit.born }
            addRun(start, RB.rnd(0.03, 0.1) * min(1.4, size * 2.5), RB.rnd(0.6, 5))
        end
    end
end

-- A scatter of fine dots.
function Faces.speck(hit, size)
    if #listOf(hit.tile, hit.axis) > 30 then return end
    local m = newMark(hit, "speck", size / 2, size / 2 * RB.rnd(0.7, 1), true)
    m.look = Shapes.pick(Shapes.sheets.speck)
    store(m)
end

-- Blood from a wound right in front of the wall: some dark blots and fine dots, and when the body goes
-- down along the wall, dots follow it.
function Faces.close(hit, size, chr)
    local function at(du, dz, angle, born)
        local z = max(hit.bottom + 0.02, hit.z + dz)
        return { tile = hit.tile, axis = hit.axis, x = hit.axis == 1 and hit.x or hit.x + du, y = hit.axis == 1 and hit.y + du or hit.y, z = z,
            bottom = hit.bottom, top = hit.top, from = hit.from, to = hit.to, wall = hit.wall, rough = hit.rough, hang = hit.hang,
            drip = hit.drip, angle = angle, born = born }
    end
    local born = hit.born or RB.now
    for _ = 1, 3 + ZombRand(3) do
        local m = newMark(at(RB.bell() * size * 0.3, RB.bell() * size * 0.12, nil, born + RB.rnd(0, 0.06)), "spot", RB.rnd(0.1, 0.19), RB.rnd(0.09, 0.16), false)
        m.look = Shapes.pick(Shapes.sheets.spot, 0, 7)
        store(m)
    end
    Faces.speck(at(0, 0, nil, born), size * 1.1)
    if RB.chance(0.7) and running < MOST_RUNNING then addRun(at(RB.bell() * size * 0.2, 0, nil, born), RB.rnd(0.04, 0.09), RB.rnd(0.8, 3)) end
    local steps = 2 + ZombRand(2)
    for i = 1, steps do
        local down = hit.z - hit.bottom
        local s = at(RB.bell() * 0.12, -down * (0.12 + 0.62 * i / steps), -PI / 2 + RB.bell() * 0.5, born + 0.1 + 0.55 * i / steps)
        s.chr = chr
        Faces.speck(s, size * RB.rnd(0.95, 1.2))
    end
end

-- Puts back a mark from the save.
function Faces.restore(m)
    m.added = RB.now
    marks[#marks + 1] = m
end

---------------------------------------------------------------- drawing

-- The quads of a mark. A run that still moves gets new ones each time.
function Faces.pieces(m)
    if m.kind == "run" then
        if m.pieces and m.piecesLen == m.len then return m.pieces end
        m.piecesLen = m.len
        local half = m.len * Shapes.METRES / 2
        -- the picture of a run stands upright: u goes across, v goes down
        m.pieces = Shapes.onWall(m.tile, m.axis, m.x, m.y, m.z - m.len / 2, m.along, half, 0, -1, m)
        return m.pieces
    end
    if not m.pieces then
        m.pieces = Shapes.onWall(m.tile, m.axis, m.x, m.y, m.z, m.along, m.across, m.angle, m.flip, m)
    end
    return m.pieces
end

---------------------------------------------------------------- update

local function finish(m)
    if m.volume <= 0.005 or m.hang then return end
    -- A step away from the face, so that the blood ends up in front of it.
    local x, y = m.x, m.y
    if m.axis == 1 then x = x + 0.05 else y = y + 0.05 end
    if m.drip then
        RB.Drops.add(x, y, m.bottom, 0, 0, 0, 0.8, m.volume)
    else
        RB.Drops.mark(x, y, floor(m.bottom + 0.01), 0.8)
    end
    m.volume = 0
end

local function stop(m)
    m.run = false
    -- It is wet all along until now.
    m.born, m.added = RB.now - m.appear, RB.now
end

local function flow(m, dt)
    if RB.now < m.born then return end
    if m.wait0 > 0 then
        m.wait0 = m.wait0 - dt
        return
    end
    -- Blood creeps in fits and starts; more blood runs faster.
    local pace = RB.noise(RB.now * 1.1 + m.seed, m.seed)
    local speed = (0.015 + min(0.12, m.volume * 0.9)) * (0.15 + 1.5 * pace * pace) * (m.rough and 0.6 or 1)
    local move = speed * dt
    m.len = m.len + move
    m.volume = m.volume - move * (m.rough and 0.45 or 0.28)
    if m.volume <= 0.004 or m.len > LONGEST_RUN then
        stop(m)
    elseif m.z - m.len <= m.bottom then
        m.len = m.z - m.bottom
        stop(m)
        finish(m)
    end
end

local function tidy(seconds)
    local wash = RB.raining and RB.washing(seconds) or 0
    local limit = RB.limits().faces
    local over = #marks - limit
    local n, count = 0, #marks
    for i = 1, count do
        local m = marks[i]
        m.tile.faceE, m.tile.faceS = nil, nil
        if wash > 0 and m.tile.outside then m.wash = m.wash + wash end
        if i <= over and m.fade then RB.hurry(m) end
        local gone = m.wash >= 1 or i <= count - limit * 1.4 or m.cancelled
        if not gone and RB.stage(m) ~= false then
            n = n + 1
            marks[n] = m
        end
    end
    for i = count, n + 1, -1 do marks[i] = nil end
    for i = 1, n do
        local list = listOf(marks[i].tile, marks[i].axis)
        list[#list + 1] = marks[i]
    end
    if n ~= count then RB.removed = RB.removed + 1 end
end

function Faces.update(dt)
    running = 0
    for i = 1, #marks do
        local m = marks[i]
        if m.run then
            running = running + 1
            flow(m, dt)
        elseif m.chr and RB.now >= m.born then
            -- The character is still on its feet: nothing followed it down the wall.
            if not m.chr:isDead() then m.cancelled = true end
            m.chr = nil
        end
    end
    tidyTimer = tidyTimer + dt
    if tidyTimer > 1 then
        if #marks > 0 then tidy(tidyTimer) end
        tidyTimer = 0
    end
end

function Faces.reset() marks, running, tidyTimer = {}, 0, 0 end
