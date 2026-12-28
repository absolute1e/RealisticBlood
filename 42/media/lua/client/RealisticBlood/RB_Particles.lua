-- Blood in the air and what it leaves on the floor. Distances are in tiles (about 1 m), heights in floor levels (about
-- 2.45 m), speeds per second. The way of a drop is worked out once (RB_Path); after that it only has to be drawn
-- until its time is up. Tables of spent particles are used again.
require "RealisticBlood/RB_Faces"

local RB = RealisticBlood
local Shapes, Path, Store = RB.Shapes, RB.Path, RB.Store
local Drops = {}
RB.Drops = Drops

local PI = math.pi
local floor, sqrt, min, max, cos, sin = math.floor, math.sqrt, math.min, math.max, math.cos, math.sin

-- The character that is bleeding now: its own drops do not stain it.
Drops.source = nil

---------------------------------------------------------------- particles

local TRACES = 8     -- ways worked out in one frame at most

local air = {}
local unused = {}
local counts = { all = 0, bit = 0, thread = 0, puff = 0, flesh = 0 }

Drops.air = function() return air end
-- For the debug counter: made since the game was started, and what found no room.
Drops.made = { bit = 0, thread = 0, puff = 0, flesh = 0 }
Drops.refused = 0

-- For the debug counter: particles, changing marks, chunks on the screen.
function Drops.counts() return counts, #Store.live(), RB.Render.visible() end

local function release(i)
    local p = air[i]
    local n = #air
    air[i] = air[n]
    air[n] = nil
    counts[p.kind] = counts[p.kind] - 1
    counts.all = n - 1
    p.source, p.hit.who = nil, nil
    unused[#unused + 1] = p
end

-- Drops go first and mist that has had its moment; the burst itself stays.
local function makeRoom(kind)
    local oldest, at = nil, RB.now + 1
    for i = 1, #air do
        local p = air[i]
        if p.born < at and (p.kind == "bit" or (p.kind == "puff" and RB.now - p.born > 0.35)) then oldest, at = i, p.born end
    end
    if not oldest and kind ~= "bit" and kind ~= "flesh" then
        for i = 1, #air do
            if air[i].born < at and RB.now - air[i].born > 0.2 then oldest, at = i, air[i].born end
        end
    end
    if oldest then release(oldest) end
    return oldest ~= nil
end

-- A particle to be filled in: "bit" (a drop), "flesh", "thread" or "puff". Nil if there is no room for it.
function Drops.particle(kind)
    if #air >= RB.limits().active * RB.load and not makeRoom(kind) then
        Drops.refused = Drops.refused + 1
        return nil
    end
    Drops.made[kind] = Drops.made[kind] + 1
    local p = unused[#unused]
    if p then unused[#unused] = nil else p = { hit = Path.newEnd() } end
    p.kind, p.born, p.traced = kind, RB.now, false
    air[#air + 1] = p
    counts[kind] = counts[kind] + 1
    counts.all = #air
    return p
end

-- size: about 1 for a normal drop. volume: blood that can run down a wall. role: "drip" leaves a mark wherever it falls,
-- "mark" does so in a burst, "show" is only seen in the air (the burst has marks of its own), "flesh" is a bit of tissue.
function Drops.add(x, y, z, vx, vy, vz, size, volume, role, home)
    local p = Drops.particle(role == "flesh" and "flesh" or "bit")
    if not p then return nil end
    p.x, p.y, p.z, p.vx, p.vy, p.vz = x, y, z, vx, vy, vz
    p.size, p.volume, p.role = size, volume or 0, role or "drip"
    p.look = ZombRand(role == "flesh" and 3 or 16)
    p.home = home or RB.tile(floor(x), floor(y), floor(z + 0.001))
    p.source = Drops.source
    return p
end

---------------------------------------------------------------- marks on the floor

local function anyWay()
    local a = RB.rnd(-PI, PI)
    return cos(a), sin(a)
end

-- Whether a small mark shows on this floor at all. In grass most drops are lost between the blades.
local function shows(tile) return tile.mat.marks >= 0.9 or RB.chance(tile.mat.marks) end

-- A mark lying at (x, y). small: vanishes some time after it is dry.
local function lay(kind, tile, x, y, along, across, dx, dy, look, small, height, born)
    local m = { kind = kind, tile = tile, x = x, y = y, along = along, across = across, dx = dx, dy = dy, look = look, small = small, height = height,
        born = born, flip = RB.chance(0.5) and 1 or -1 }
    RB.setTimes(m, small)
    return Store.add(m)
end

-- Where many small marks lie already a new one melts into one of them. Returns true if it did.
function Drops.melt(tile, axis, x, y, z, size)
    local limits = RB.limits()
    local n = axis == 1 and tile.east or axis == 2 and tile.south or tile.marks
    if n < (axis and limits.onFace or limits.onTile) then return false end
    local m = Store.partner(tile, axis, x, y, z, true)
    if not m then return false end
    if RB.isDry(m) then
        -- fresh blood does not make old blood fresh again: it takes its place
        Store.remove(m)
        return false
    end
    m.grown = (m.grown or 1) * 1.1
    if m.grown < 1.6 then
        m.along, m.across, m.pieces = m.along * 1.1, m.across * 1.1, nil
        m.coarse = nil
        Store.changed(m.chunk)
    end
    return true
end

-- A small drop lying on the floor. It flew along (vx, vy); height: lies on furniture.
local function addSpot(tile, x, y, size, vx, vy, height)
    if not shows(tile) then return end
    local speed = sqrt(vx * vx + vy * vy)
    local long = speed > 1.1
    local r = RB.rnd(0.10, 0.17) * size
    local pool = not height and RB.Pools.at(x, y, tile.z)
    if pool and not RB.Pools.isDry(pool) then return end   -- it melts into the wet puddle
    if Drops.melt(tile, nil, x, y, 0) then return end
    local dx, dy
    if long then dx, dy = vx / speed, vy / speed else dx, dy = anyWay() end
    if not height then x, y = RB.keepOff(tile, x, y, r * 0.6) end
    local m = lay("spot", tile, x, y, long and r * min(1.7, 1.05 + speed * 0.12) or r, r * RB.rnd(0.8, 1), dx, dy,
        long and Shapes.pick(Shapes.sheets.spot, 8, 15) or Shapes.pick(Shapes.sheets.spot, 0, 7), true, height)
    m.over = pool ~= nil
end

-- A small blot on the floor, without a drop that flew there.
function Drops.mark(x, y, tz, size)
    local tile = RB.tile(floor(x), floor(y), tz)
    if tile.solid then addSpot(tile, x, y, size, 0, 0) end
end

-- A scatter of fine dots, stretched and thinning out along (dx, dy). size: length in tiles.
function Drops.speck(x, y, tz, dx, dy, size, wide, born)
    local tile = RB.tile(floor(x), floor(y), tz)
    if not tile.solid or not shows(tile) or Drops.melt(tile, nil, x, y, 0) then return end
    lay("speck", tile, x, y, size / 2, size / 2 * (wide or RB.rnd(0.5, 0.75)), dx, dy, Shapes.pick(Shapes.sheets.speck), true, nil, born)
end

-- What a whole hit leaves on the floor: a fan of blots, streaks and dots. (x, y): below the wound. length in tiles.
function Drops.burst(home, x, y, dx, dy, length, wide, born)
    local cx, cy = x + dx * length * 0.5, y + dy * length * 0.5
    local tile = home
    if not tile.solid and not tile.water then tile = RB.groundBelow(x, y, home.z) end
    if not tile then return end
    if tile.water then
        Drops.cloud(cx, cy, tile.z, length)
        return
    end
    -- New blood on a tile with several large marks: the oldest of them gives way.
    local c = Store.chunk(floor(cx / 8), floor(cy / 8), tile.z)
    if c then
        local n, old = 0, nil
        for i = 1, #c.marks do
            local m = c.marks[i]
            if m.kind == "burst" and not m.gone and (m.x - cx) * (m.x - cx) + (m.y - cy) * (m.y - cy) < 0.5 then
                n = n + 1
                old = old or m
            end
        end
        if n >= RB.limits().onTile / 2 + 1 then Store.remove(old) end
    end
    lay("burst", tile, cx, cy, length / 2, length / 4 * wide, dx, dy, Shapes.pick(Shapes.sheets.burst), false, nil, born)
end

-- A large splash on the floor. It stays when it is dry.
function Drops.splash(x, y, tz, dx, dy, size)
    local tile = RB.tile(floor(x), floor(y), tz)
    if tile.solid then
        lay("wall", tile, x, y, size / 2, size / 2 * RB.rnd(0.7, 0.95), dx, dy, Shapes.pick(Shapes.sheets.wall), false)
    end
end

-- A tongue of a puddle that follows a joint of the floor. It dries together with the puddle.
function Drops.seam(x, y, tz, dx, dy, length, pool)
    local tile = RB.tile(floor(x), floor(y), tz)
    if not tile.solid then return end
    local m = { kind = "spot", tile = tile, x = x + dx * length * 0.4, y = y + dy * length * 0.4, along = length, across = RB.rnd(0.035, 0.055),
        dx = dx, dy = dy, look = Shapes.pick(Shapes.sheets.spot, 8, 15), small = false, flip = 1,
        born = pool.born + pool.grow * RB.rnd(0.55, 0.8), appear = pool.grow * 0.5 }
    RB.setTimes(m, false)
    m.dry = pool.dry * RB.rnd(0.3, 0.6)
    Store.add(m)
end

-- Blood spreading in water.
function Drops.cloud(x, y, tz, size)
    local m = lay("cloud", RB.tile(floor(x), floor(y), tz), x, y, 1, 1, 1, 0, Shapes.pick(Shapes.sheets.mist), false)
    m.size, m.life = size, RB.rnd(4, 7)
end

local function layFlesh(p, tile, x, y, height)
    if not height then x, y = RB.keepOff(tile, x, y, 0.08) end
    lay("flesh", tile, x, y, 0.1 * p.size, 0.09 * p.size, 1, 0, p.look, false, height)
end

-- The images of a mark on the floor.
function Drops.pieces(m, coarse)
    local field = coarse and "coarse" or "pieces"
    if not m[field] then
        if not m.tile.square then return nil end
        m[field] = Shapes.onFloor(m.tile, m.x, m.y, m.along, m.across, m.dx, m.dy, m.flip, m.height, coarse)
    end
    return m[field]
end

---------------------------------------------------------------- landing

local function arrive(p)
    local h = p.hit
    local what, tile = h.what, h.tile
    if what == "gone" then return end
    if p.kind == "flesh" then
        if what == "top" then layFlesh(p, tile, h.x, h.y, h.z)
        elseif what ~= "water" then
            local ground = tile.solid and tile or RB.groundBelow(h.x, h.y, tile.z)
            if ground and ground.solid then layFlesh(p, ground, h.x, h.y) end
        end
    elseif what == "water" then
        if p.role ~= "show" then Drops.cloud(h.x, h.y, tile.z, 0.6) end
    elseif what == "person" then RB.stainCharacter(h.who, h.z)
    elseif what == "vehicle" then RB.stainVehicle(h.who, h.x, h.y, h.z)
    elseif p.role == "show" then return
    elseif what == "floor" then addSpot(tile, h.x, h.y, p.size, p.vx, p.vy)
    elseif what == "top" then addSpot(tile, h.x, h.y, p.size, p.vx, p.vy, h.z)
    elseif what == "face" and RB.wallsEnabled() and RB.chance(RB.wallAmount()) then
        local along = h.axis == 1 and p.vy or p.vx
        local up = (p.vz - 2 * Path.FALL * h.t) * Shapes.METRES
        local angle = nil
        if along * along + up * up > 2.2 then angle = math.atan2(up, along) end
        RB.Faces.drop(h, p.size * (h.small and 0.6 or 1), h.small and 0 or p.volume, angle)
    end
end

function Drops.update()
    local budget = TRACES
    local i = 1
    while i <= #air do
        local p = air[i]
        local age = RB.now - p.born
        local done = false
        if p.kind == "bit" or p.kind == "flesh" then
            if not p.traced and (budget > 0 or age > 0.1) then
                budget = budget - 1
                p.traced = true
                Path.trace(p.hit, p.home, p.x, p.y, p.z, p.vx, p.vy, p.vz, p.source)
            end
            if p.traced and age >= p.hit.t then
                arrive(p)
                done = true
            end
        else
            done = age >= p.life
        end
        if done then release(i) else i = i + 1 end
    end
end

function Drops.reset()
    air = {}
    for kind in pairs(counts) do counts[kind] = 0 end
    Drops.source = nil
    Drops.refused = 0
end
