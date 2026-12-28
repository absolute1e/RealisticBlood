-- Blood on upright surfaces: walls, doors, windows, fences, furniture, tree trunks. A drop sticks
-- where it hits; if there is enough blood it runs down, gets thinner on the way, joins other runs,
-- and what reaches the bottom drips off or starts a puddle.
require "RealisticBlood/RB_Fluid"

local RB = RealisticBlood
local Faces = {}
RB.Faces = Faces

local min, max, floor, abs, sqrt, atan2 = math.min, math.max, math.floor, math.abs, math.sqrt, math.atan2
local PI2 = math.pi * 2
local LEVEL = 2.45   -- metres in one floor level

local marks = {}
local running = 0
local tidyTimer = 0

Faces.changed = 0   -- when a mark was added or a run stopped for the last time

Faces.marks = function() return marks end
Faces.running = function() return running end

-- Only two directions of faces can be seen from the camera: those looking east (axis 1, x is fixed)
-- and those looking south (axis 2, y is fixed).
-- hit: tile, axis, x, y, z, bottom (height where the face ends), size, volume, along and up (speed
-- of the drop along the face), rough, wall (true for a wall of the tile), drip (falls off at the bottom).
function Faces.add(hit)
    local key = hit.axis == 1 and "faceE" or "faceS"
    local list = hit.tile[key]
    if not list then
        list = {}
        hit.tile[key] = list
    end
    local u = hit.axis == 1 and hit.y or hit.x
    local volume = hit.volume
    -- Blood that lands on a run or right above it feeds that run.
    for i = 1, #list do
        local m = list[i]
        if abs(m.u - u) < 0.035 and hit.z > m.z - m.len - 0.02 and hit.z - m.z < 0.12 and m.bottom == hit.bottom then
            m.volume = m.volume + hit.volume
            m.born = RB.now
            if not m.run and m.volume > 0.035 then m.run = true end
            if hit.z - m.z < 0.02 then return end
            volume = 0
            break
        end
    end
    -- Blood does not run over an open window below it, and marks do not stick out over the end of a wall.
    local reach = hit.reach or 0
    if hit.from and hit.to - hit.from > reach * 2 then
        u = max(hit.from + reach, min(hit.to - reach, u))
    elseif hit.from then
        u = (hit.from + hit.to) / 2
    end
    if hit.axis == 1 then hit.y = u else hit.x = u end
    local up = (hit.up or 0) * LEVEL
    local speed = sqrt(hit.along * hit.along + up * up)
    local m = {
        tile = hit.tile, axis = hit.axis, x = hit.x, y = hit.y, z = hit.z, u = u, bottom = hit.bottom,
        size = hit.size * RB.rnd(0.7, 1.3), volume = volume, len = 0, run = volume > 0.035,
        hang = hit.hang, wait = RB.rnd(0.05, 0.7), seed = RB.rnd(0, 100), rough = hit.rough, wall = hit.wall, drip = hit.drip,
        long = speed > 2.2, dir = floor(atan2(up, hit.along) / PI2 * 8 + 8.5) % 8, look = ZombRand(3),
        born = RB.now, rests = RB.now, wash = 0,
    }
    Faces.changed = RB.now
    marks[#marks + 1] = m
    list[#list + 1] = m
end

-- Puts back a mark from the save.
function Faces.restore(m)
    marks[#marks + 1] = m
end

local function finish(m)
    if m.volume <= 0.005 or m.hang then return end
    -- A step away from the face, so that the blood ends up in front of it.
    local x, y = m.x, m.y
    if m.axis == 1 then x = x + 0.05 else y = y + 0.05 end
    if m.drip then
        RB.Drops.add(x, y, m.bottom, 0, 0, 0, 0.8, m.volume, false)
    else
        RB.Drops.mark(x, y, floor(m.bottom + 0.01), 0.9 + min(0.5, m.volume * 4))
    end
    m.volume = 0
end

local function stop(m)
    m.run = false
    m.rests, Faces.changed = RB.now, RB.now
end

local function flow(m, dt)
    if m.wait > 0 then
        m.wait = m.wait - dt
        return
    end
    -- Blood creeps in fits and starts; more blood runs faster.
    local pace = RB.noise(RB.now * 1.3 + m.seed, m.seed)
    local speed = (0.02 + min(0.24, m.volume * 1.6)) * (0.15 + 1.5 * pace * pace) * (m.rough and 0.6 or 1)
    local move = speed * dt
    m.len = m.len + move
    m.volume = m.volume - move * (m.rough and 0.65 or 0.4)
    if m.volume <= 0.004 then
        stop(m)
    elseif m.z - m.len <= m.bottom then
        m.len = m.z - m.bottom
        stop(m)
        finish(m)
    end
end

-- Dry blood stays on a wall; only rain washes it off.
function Faces.alpha(m) return max(0, 1 - m.wash) * RB.dryAlpha(m.born) end

local function tidy()
    if RB.raining then
        for i = 1, #marks do
            if marks[i].tile.outside then marks[i].wash = marks[i].wash + RB.washing(1.5) end
        end
    end
    local over = #marks - RB.limits().faces
    local keep = {}
    for i = 1, #marks do
        local m = marks[i]
        m.tile.faceE, m.tile.faceS = nil, nil
        if i <= over then
            -- The oldest marks make room and may leave one of the game's own faint marks behind.
            if m.wall and RB.chance(0.1) then RB.wallStain(m.tile, m.axis == 2) end
        elseif m.wash < 1 then keep[#keep + 1] = m end
    end
    for i = 1, #keep do
        local m = keep[i]
        local key = m.axis == 1 and "faceE" or "faceS"
        local list = m.tile[key]
        if not list then
            list = {}
            m.tile[key] = list
        end
        list[#list + 1] = m
    end
    if #keep ~= #marks then RB.removed = RB.removed + 1 end
    marks = keep
end

function Faces.update(dt)
    running = 0
    for i = 1, #marks do
        local m = marks[i]
        if m.run then
            running = running + 1
            flow(m, dt)
        end
    end
    tidyTimer = tidyTimer + dt
    if tidyTimer > 1.5 then
        tidyTimer = 0
        if #marks > 0 then tidy() end
    end
end

function Faces.reset()
    marks, running, tidyTimer = {}, 0, 0
    Faces.changed = 0
end
