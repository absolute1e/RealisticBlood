-- Blood on upright surfaces: walls, doors, windows, fences, furniture, tree trunks. What hits them leaves an
-- uneven splash; now and then a drop gathers in it and creeps down to the floor. The thin trail it leaves becomes a part of the wall.
-- h is always the end of a flight (RB_Path) with what = "face".
require "RealisticBlood/RB_Pools"

local RB = RealisticBlood
local Shapes, Store = RB.Shapes, RB.Store
local Faces = {}
RB.Faces = Faces

local min, max, floor, abs, sqrt = math.min, math.max, math.floor, math.abs, math.sqrt
local PI = math.pi

local MOST_RUNNING = 30      -- at the same time: each takes two images until it is down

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
    m.appear = RB.rnd(0.03, 0.06)      -- blood that hits a wall is there at once
    return m
end

-- The tile on the other side of a wall.
local function behind(tile, axis) return RB.tile(tile.x - (axis == 1 and 1 or 0), tile.y - (axis == 1 and 0 or 1), tile.z) end

-- Where a run that starts at the place u along a wall and at height z ends: the foot of the wall or the frame of an empty window. Second:
-- true for a frame. Nil if there is no wall at this place, only air.
local function endOf(tile, axis, u, z)
    local edge = RB.edge(tile, behind(tile, axis))
    if not edge or edge.mesh then return nil end
    if z > tile.z + min(1, edge.top) then return nil end
    if edge.hole == "open" and not RB.besideHole(u - (axis == 1 and tile.y or tile.x)) then
        if z - tile.z >= RB.HOLE_HIGH then return tile.z + RB.HOLE_HIGH + 0.02, true end
        if z - tile.z > RB.HOLE_LOW then return nil end
    end
    return tile.z, false
end

local function startRun(m, volume, delay)
    m.volume, m.len, m.run, m.wait0, m.wait1, m.seed, m.appear, m.way, m.begun = volume, 0, true, delay, delay, RB.rnd(0, 100), 0.01, 0, RB.now
    running = running + 1
    return Store.add(m)
end

-- One splash feeds one run, sometimes two, seldom three, and they are never spaced like the teeth of a comb. True if there is no place for another one here.
-- Runs of earlier shots do not count, but nothing flows right beside them. drop: a single drop that hit the wall there.
local SPLASH, DROP, RECENT = 0.75, 0.35, 6      -- tiles to each side, for a drop fewer: one beside the splash runs by itself; seconds
local places = {}
local function crowded(tile, axis, x, y, drop)
    local c = Store.chunk(floor(tile.x / 8), floor(tile.y / 8), tile.z)
    if not c then return false end
    local n, here, apart = 0, axis == 1 and y or x, RB.rnd(0.1, 0.32)
    for i = 1, #c.marks do
        local m = c.marks[i]
        if m.kind == "trail" and not m.gone and m.axis == axis and abs(axis == 1 and m.x - x or m.y - y) < 0.1 then
            local there = axis == 1 and m.y or m.x
            local d = abs(there - here)
            if d < 0.09 then return true end
            if m.begun and RB.now - m.begun < RECENT and d < (drop and DROP or SPLASH) then
                n = n + 1
                places[n] = there
                if d < apart then return true end
            end
        end
    end
    if n >= 3 or drop and n > 0 and not RB.chance(0.3) then return n > 0 end
    if n == 2 then
        -- the two gaps between three runs have to differ
        local low, high = min(places[1], places[2]), max(places[1], places[2])
        local one, two = high - low, here < low and low - here or here > high and here - high or here - low
        if here > low and here < high then one = high - here end
        if max(one, two) < 1.7 * min(one, two) then return true end
    end
    return false
end

-- A run below a point of a face. volume: size of the drop it leaves at the foot. delay: how long the drop gathers.
local function addRun(h, volume, delay, du, dz, born, drop)
    if running >= MOST_RUNNING then return end
    local m = newMark(h, "trail", Shapes.pick(Shapes.sheets.trail), 0.03, 0.03, false, du, dz, 0, born)
    if m.wall then
        -- it may have come to the next tile, where the wall can have a window, or around a corner
        local tile, axis, x, y = Shapes.wallAt(h.tile, h.axis, h.x, h.y, h.axis == 1 and m.y or m.x)
        if not tile then return end
        m.tile, m.axis, m.x, m.y = tile, axis, x, y
        m.bottom, m.hang = endOf(tile, axis, axis == 1 and y or x, m.z)
        if not m.bottom then return end
    else
        local field = m.axis == 1 and "y" or "x"
        if m.from then m[field] = max(m.from + 0.04, m[field]) end
        if m.to then m[field] = min(m.to - 0.04, m[field]) end
    end
    if m.z - m.bottom < 0.02 or crowded(m.tile, m.axis, m.x, m.y, drop) then return end
    startRun(m, volume, delay)
    return true
end

-- A mark from a save. Runs of older versions that were still on their way go on as new ones.
function Faces.restore(m)
    if m.run then
        m.kind, m.look = "trail", m.look % Shapes.sheets.trail.count
        if m.wall and m.z - m.bottom < 0.02 then m.run = false end
    end
    if m.kind == "trail" and m.run then
        -- how far it is on its way, from its length: see lengthAt
        local part = min(1, m.len / max(0.01, m.z - m.bottom))
        m.way, m.wait1 = (1.75 - sqrt(max(0, 3.0625 - 3 * part))) / 1.5, 1
    end
    return Store.add(m)
end

-- A single drop. volume: blood that may run down. angle: the way it flew over the face, nil if it was slow.
function Faces.drop(h, size, volume, angle)
    if RB.Drops.melt(h.tile, h.axis, h.x, h.y, h.z) then return end
    local look = Shapes.pick(Shapes.sheets.spot, angle and Shapes.STREAKS or Shapes.DROPS)
    Store.add(newMark(h, "spot", look, size * (angle and 0.17 or 0.13), size * 0.13, true, 0, 0, angle))
    -- A drop with a tail runs down, of the round ones only some do. Each gathers for a time of its own before it goes.
    if volume >= 0.03 and (angle or RB.chance(0.35)) then addRun(h, volume * 0.6, RB.rnd(0.3, 3.5), 0, 0, nil, true) end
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
    if n >= 10 then Store.remove(old) end
end

-- The mark of a whole splash: dark middle, pale halo, blots and dots. size: width in tiles.
function Faces.splash(h, size, born)
    makePlace(h)
    Store.add(newMark(h, "wall", Shapes.pick(Shapes.sheets.wall), size / 2, size / 2 * RB.rnd(0.85, 1.1), false, 0, 0, nil, born))
    local runs = 1 + (RB.chance(0.4) and 1 or 0) + (size > 0.4 and RB.chance(0.15) and 1 or 0)
    for _ = 1, runs do
        for _ = 1, 8 do
            if addRun(h, RB.rnd(0.03, 0.1) * min(1.4, size * 2.5), RB.rnd(0.6, 5), RB.bell() * size * 0.75, -RB.rnd(0, size * 0.1), born) then break end
        end
    end
end

-- A scatter of fine dots.
function Faces.speck(h, size, du, dz, angle, born)
    if RB.Drops.melt(h.tile, h.axis, h.x, h.y, h.z) then return nil end
    return Store.add(newMark(h, "speck", Shapes.pick(Shapes.sheets.speck), size / 2, size / 2 * RB.rnd(0.7, 1), true, du or 0, dz or 0, angle, born))
end

-- Blood from a wound right in front of the wall: dark blots, and with `low` dots further down as well.
function Faces.close(h, size, low, born)
    makePlace(h)
    Store.add(newMark(h, "wall", Shapes.pick(Shapes.sheets.wall), size / 2, size / 2 * RB.rnd(0.8, 1), false, 0, 0, nil, born))
    Store.add(newMark(h, "spot", Shapes.pick(Shapes.sheets.spot, Shapes.DROPS), RB.rnd(0.12, 0.19), RB.rnd(0.10, 0.16), false,
        RB.bell() * size * 0.4, RB.bell() * size * 0.12, nil, born + RB.rnd(0, 0.04)))
    addRun(h, RB.rnd(0.04, 0.09), RB.rnd(0.8, 3), RB.bell() * size * 0.2, 0, born)
    if not low then return end
    local down = h.z - h.bottom
    for i = 1, 2 do Faces.speck(h, size * RB.rnd(1.1, 1.4), RB.bell() * 0.12, -down * 0.38 * i, -PI / 2 + RB.bell() * 0.5, born + RB.rnd(0.01, 0.05) * i) end
end

---------------------------------------------------------------- drawing

-- The images of a mark.
function Faces.pieces(m)
    if m.kind ~= "run" then
        if not m.pieces then
            m.pieces = Shapes.onWall(m.tile, m.axis, m.x, m.y, m.z, m.along, m.across, m.angle, m.flip, m)
            for i = 1, #m.pieces do m.pieces[i].mark = m end
        end
        return m.pieces
    end
    -- a run of an older version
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

-- The pictures of a run lie on whole pixels of the map, one to one, as they will when it is a part of the wall: left end, upper end and
-- length of the trail.
function Faces.place(m)
    local top = floor((m.x + m.y) * 32 - m.z * 192 + 0.5)
    return floor((m.x - m.y) * 64 + 0.5) - 5, top, max(1, floor((m.x + m.y) * 32 - m.bottom * 192 + 0.5) - top)
end

---------------------------------------------------------------- runs

-- It has come to its end: at the foot of the wall it leaves a drop, from the frame of a window or an open edge it falls.
local function finish(m)
    -- A step away from the face, so that the blood ends up in front of it.
    local x, y = m.x, m.y
    if m.axis == 1 then x = x + 0.05 else y = y + 0.05 end
    if m.wall and not m.hang and not m.tile.solid and not m.tile.stairs then
        -- no floor here: the wall goes on one level down, or the blood falls
        local below = RB.tile(m.tile.x, m.tile.y, m.tile.z - 1)
        local bottom, hang = endOf(below, m.axis, m.axis == 1 and m.y or m.x, m.bottom - 0.01)
        if bottom and running < MOST_RUNNING + 8 then
            local n = {}
            for _, k in ipairs({ "axis", "x", "y", "from", "to", "wall", "rough", "along", "across", "angle", "flip", "alpha", "drip" }) do n[k] = m[k] end
            n.kind, n.look, n.tile, n.z, n.bottom, n.top, n.hang, n.small, n.born = "trail", Shapes.pick(Shapes.sheets.trail), below, m.bottom, bottom, m.bottom, hang, false, RB.now
            RB.setTimes(n, false)
            startRun(n, m.volume, 0)
            return
        end
        m.drip = true
    end
    if m.drip or m.hang then RB.Drops.add(x, y, m.bottom, 0, 0, 0, 0.8, 0, "drip", m.tile)
    else RB.Drops.mark(x, y, floor(m.bottom + 0.01), 0.6 + min(0.35, m.volume * 3)) end
end

-- It starts fast and gets slower on its way. Each has its own time: half a wall takes 6 to 26 seconds.
local function lengthAt(way) return way * (1.75 - 0.75 * way) end

local function flow(m, dt)
    if m.wait0 > 0 then
        m.wait0 = m.wait0 - dt
        return
    end
    local whole = m.z - m.bottom
    local own = m.seed * 0.618
    local seconds = (6 + 20 * (own - floor(own))) * (0.5 + whole) * (m.rough and 1.25 or 1)
    -- never quite even, but it does not stop
    m.way = min(1, m.way + dt / seconds * (0.65 + 0.7 * RB.noise(RB.now * 0.9 + m.seed, m.seed)))
    m.len = whole * lengthAt(m.way)
    if m.way >= 1 then
        m.run, m.len = false, whole
        m.born, m.madeAt = RB.now - m.appear, RB.now   -- it was wet all along until now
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
        end
    end
end

function Faces.reset() running = 0 end
