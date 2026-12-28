-- Blood on upright surfaces: walls, doors, windows, fences, furniture, tree trunks. What hits them leaves an
-- uneven splash; now and then a thin run creeps down from its middle some time later.
-- h is always the end of a flight (RB_Path) with what = "face".
require "RealisticBlood/RB_Pools"

local RB = RealisticBlood
local Shapes, Store = RB.Shapes, RB.Store
local Faces = {}
RB.Faces = Faces

local min, max, floor, abs = math.min, math.max, math.floor, math.abs
local PI = math.pi

local MOST_RUNNING = 16
local LONGEST_RUN = 0.55     -- floor levels

local running = 0
Faces.running = function() return running end

-- (du, dz): shift along the face and up.
local function newMark(h, kind, look, along, across, small, du, dz, angle, born)
    local bottom = h.bottom
    local z = max(bottom + 0.02, min(h.z + dz, h.top - 0.02))
    local m = {
        kind = kind, look = look, tile = h.tile, axis = h.axis, x = h.axis == 1 and h.x or h.x + du, y = h.axis == 1 and h.y + du or h.y, z = z,
        bottom = bottom, top = h.top, from = h.from, to = h.to, wall = h.wall, rough = h.rough, hang = h.hang, drip = h.drip,
        along = along, across = across, small = small, angle = angle or RB.rnd(-PI, PI), flip = RB.chance(0.5) and 1 or -1,
        born = born, alpha = h.rough and 0.85 or 1,
    }
    RB.setTimes(m, small)
    return m
end

-- A thin run below a point of a face. volume decides how far it gets, delay is how long it waits.
local function addRun(h, volume, delay, du, dz, born)
    if running >= MOST_RUNNING then return end
    running = running + 1
    local half = RB.rnd(0.022, 0.034)
    local m = newMark(h, "run", Shapes.pick(Shapes.sheets.run), half, half, false, du, dz, 0, born)
    m.volume, m.len, m.run, m.wait0, m.seed, m.appear = volume, 0, true, delay, RB.rnd(0, 100), 0.01
    Store.add(m)
end

-- A single drop. volume: blood that may run down. angle: the way it flew over the face, nil if it was slow.
function Faces.drop(h, size, volume, angle)
    if RB.Drops.melt(h.tile, h.axis, h.x, h.y, h.z) then return end
    local look = angle and Shapes.pick(Shapes.sheets.spot, 8, 15) or Shapes.pick(Shapes.sheets.spot, 0, 7)
    Store.add(newMark(h, "spot", look, size * (angle and 0.17 or 0.13), size * 0.13, true, 0, 0, angle))
    if volume > 0.03 and RB.chance(0.35) then addRun(h, volume * 0.6, RB.rnd(0.3, 1.5), 0, 0) end
end

-- Large marks on one face are limited too: the oldest gives way.
local function makePlace(h)
    local c = Store.chunk(floor(h.tile.x / 8), floor(h.tile.y / 8), h.tile.z)
    if not c then return end
    local n, old = 0, nil
    for i = 1, #c.marks do
        local m = c.marks[i]
        if m.tile == h.tile and m.axis == h.axis and m.kind == "wall" and not m.gone then
            n = n + 1
            old = old or m
        end
    end
    if n >= RB.limits().onFace then Store.remove(old) end
end

-- The mark of a whole splash: dark middle, pale halo, blots and dots. size: width in tiles.
function Faces.splash(h, size, born)
    makePlace(h)
    Store.add(newMark(h, "wall", Shapes.pick(Shapes.sheets.wall), size / 2, size / 2 * RB.rnd(0.85, 1.1), false, 0, 0, nil, born))
    local runs = RB.chance(0.75) and 1 + ZombRand(size > 0.4 and 2 or 1) or 0
    for _ = 1, runs do
        addRun(h, RB.rnd(0.03, 0.1) * min(1.4, size * 2.5), RB.rnd(0.6, 5), RB.bell() * size * 0.2, -RB.rnd(0, size * 0.06), born)
    end
end

-- A scatter of fine dots.
function Faces.speck(h, size, du, dz, angle, born)
    if RB.Drops.melt(h.tile, h.axis, h.x, h.y, h.z) then return nil end
    return Store.add(newMark(h, "speck", Shapes.pick(Shapes.sheets.speck), size / 2, size / 2 * RB.rnd(0.7, 1), true, du or 0, dz or 0, angle, born))
end

-- Blood from a wound right in front of the wall: dark blots, and when the body goes down along the wall, dots follow it.
function Faces.close(h, size, chr, born)
    makePlace(h)
    Store.add(newMark(h, "wall", Shapes.pick(Shapes.sheets.wall), size / 2, size / 2 * RB.rnd(0.8, 1), false, 0, 0, nil, born))
    Store.add(newMark(h, "spot", Shapes.pick(Shapes.sheets.spot, 0, 7), RB.rnd(0.12, 0.19), RB.rnd(0.10, 0.16), false,
        RB.bell() * size * 0.4, RB.bell() * size * 0.12, nil, born + 0.04))
    if RB.chance(0.7) then addRun(h, RB.rnd(0.04, 0.09), RB.rnd(0.8, 3), RB.bell() * size * 0.2, 0, born) end
    if not chr then return end
    local down = h.z - h.bottom
    for i = 1, 2 do
        local m = Faces.speck(h, size * RB.rnd(1.1, 1.4), RB.bell() * 0.12, -down * 0.38 * i, -PI / 2 + RB.bell() * 0.5, born + 0.15 + 0.25 * i)
        if m then m.chr = chr end
    end
end

---------------------------------------------------------------- drawing

-- The images of a mark. A run that still moves only has the corners of its one image moved.
function Faces.pieces(m)
    if m.kind ~= "run" then
        if not m.pieces then m.pieces = Shapes.onWall(m.tile, m.axis, m.x, m.y, m.z, m.along, m.across, m.angle, m.flip, m) end
        return m.pieces
    end
    if m.pieces and m.drawnLen == m.len then return m.pieces end
    if not m.pieces then m.pieces = { { tile = m.tile, u1 = 0, v1 = 0, u2 = 1, v2 = 0, u3 = 1, v3 = 1, u4 = 0, v4 = 1 } } end
    m.drawnLen = m.len
    local p, w = m.pieces[1], m.along
    local ax, ay, bx, by = m.x, m.y - w, m.x, m.y + w
    if m.axis == 2 then ax, ay, bx, by = m.x - w, m.y, m.x + w, m.y end
    local top, low = m.z * 192, (m.z - m.len) * 192
    p.x1, p.y1 = (ax - ay) * 64, (ax + ay) * 32 - top
    p.x2, p.y2 = (bx - by) * 64, (bx + by) * 32 - top
    p.x3, p.y3 = p.x2, (bx + by) * 32 - low
    p.x4, p.y4 = p.x1, (ax + ay) * 32 - low
    -- in front of its upper end, the nearest point
    p.x, p.y, p.z = m.x + 0.06, m.y + 0.06, m.z
    return m.pieces
end

---------------------------------------------------------------- runs

local function finish(m)
    if m.volume <= 0.005 or m.hang then return end
    -- A step away from the face, so that the blood ends up in front of it.
    local x, y = m.x, m.y
    if m.axis == 1 then x = x + 0.05 else y = y + 0.05 end
    if m.drip then RB.Drops.add(x, y, m.bottom, 0, 0, 0, 0.8, m.volume, "drip", m.tile)
    else RB.Drops.mark(x, y, floor(m.bottom + 0.01), 0.8) end
    m.volume = 0
end

local function stop(m)
    m.run = false
    m.born, m.madeAt = RB.now - m.appear, RB.now   -- it was wet all along until now
end

local function flow(m, dt)
    if m.wait0 > 0 then
        m.wait0 = m.wait0 - dt
        return
    end
    -- Blood creeps in fits and starts; more blood runs faster.
    local pace = RB.noise(RB.now * 1.1 + m.seed, m.seed)
    local move = (0.015 + min(0.12, m.volume * 0.9)) * (0.15 + 1.5 * pace * pace) * (m.rough and 0.6 or 1) * dt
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

function Faces.update(dt)
    running = 0
    local live = Store.live()
    for i = 1, #live do
        local m = live[i]
        if m.run and not m.gone then
            running = running + 1
            if RB.now >= m.born then flow(m, dt) end
        elseif m.chr and RB.now >= m.born then
            -- The character is still on its feet: nothing followed it down the wall.
            if not m.chr:isDead() then Store.remove(m) end
            m.chr = nil
        end
    end
end

function Faces.reset() running = 0 end
