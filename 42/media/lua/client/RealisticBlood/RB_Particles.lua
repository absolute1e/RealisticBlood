-- Blood in the air and what it leaves on the floor. Distances are in tiles (about 1 m), heights in floor levels (about
-- 2.45 m), speeds per second. The way of a drop is worked out once (RB_Path); after that it only has to be drawn
-- until its time is up. Tables of spent particles are used again.
require "RealisticBlood/RB_Faces"

local RB = RealisticBlood
local Shapes, Path, Store, Floor = RB.Shapes, RB.Path, RB.Store, RB.Floor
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
    if #air >= RB.limits().active and not makeRoom(kind) then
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

-- For the rehearsal after loading (RB_Render): whatever act() lets fly is forgotten at once.
function Drops.rehearse(act)
    local real, made, refused = air, Drops.made, Drops.refused
    air, Drops.made = {}, { bit = 0, thread = 0, puff = 0, flesh = 0 }
    act()
    for i = #air, 1, -1 do release(i) end
    air, Drops.made, Drops.refused = real, made, refused
    counts.all = #air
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
    p.source, p.dab = Drops.source, nil
    return p
end

---------------------------------------------------------------- marks on the floor

local function anyWay()
    local a = RB.rnd(-PI, PI)
    return cos(a), sin(a)
end

-- Whether a small mark shows on this floor at all. In grass most drops are lost between the blades.
local function shows(tile) return tile.mat.marks >= 0.9 or RB.chance(tile.mat.marks) end

-- The marks there are: the sheet for drawing them while they spread, the first shape of the sheet or a list of its shapes, and whether they
-- vanish some time after they are dry.
local MARKS = {
    burst = { sheet = "burst", first = 0 }, spray = { sheet = "spray", first = 0 }, splash = { sheet = "wall", first = 0 }, seam = { sheet = "spot", first = 8 },
    flesh = { sheet = "flesh", first = 0 }, speck = { sheet = "speck", first = 0, small = true }, drop = { sheet = "spot", cells = Shapes.DROPS, small = true },
    streak = { sheet = "spot", cells = Shapes.STREAKS, small = true },
    -- what a blow with something blunt leaves
    dot = { sheet = "dab", first = 0, small = true }, tear = { sheet = "dab", first = 12, small = true },
    dust = { sheet = "dab", first = 24, small = true }, blot = { sheet = "dab", first = 32, small = true },
    line = { sheet = "spot", cells = Shapes.STREAKS, small = true },
}
local recent = {}      -- by name: the shapes used last

-- A shape for a large mark at (x, y): none that lies near it already, or two of a kind side by side would give it away.
local NEAR = 1.7 * 1.7
local around = {}
local function shapeApart(name, tile, x, y, n)
    for i = 0, n - 1 do around[i] = 0 end
    for cy = floor((y - 1.7) / 8), floor((y + 1.7) / 8) do
        for cx = floor((x - 1.7) / 8), floor((x + 1.7) / 8) do
            local c = Store.chunk(cx, cy, tile.z)
            if c then
                for i = 1, #c.marks do
                    local m = c.marks[i]
                    if m.turned == name and not m.gone and (m.x - x) * (m.x - x) + (m.y - y) * (m.y - y) < NEAR then around[m.shape] = (around[m.shape] or 0) + 1 end
                end
            end
        end
    end
    if not recent[name] then recent[name] = {} end
    local best, least = 0, 999
    local start = Shapes.fresh(recent[name], n)
    for i = 0, n - 1 do
        local k = (start + i) % n
        if around[k] < least then best, least = k, around[k] end
        if least == 0 then break end
    end
    return best
end

-- Gives a mark to the floor, or to the lists of what is drawn if the floor cannot take it.
local function settle(m)
    if not Floor.takes(m) then return Store.add(m) end
    Store.add(m, true)
    Floor.await(m)
    return m
end

-- True if a picture of half length a and half width b, pointing along (dx, dy), lies on the top of furniture as a whole. A long table or a row of counters is one top.
local function fits(x, y, dx, dy, a, b, z, top)
    local nu, nv = math.ceil(a * 2 / 0.06), math.ceil(b * 2 / 0.06)
    -- the corners first: they are what is over the edge most of the time
    for k = 0, 3 do
        local u, v = (k % 2 * 2 - 1) * a, (k < 2 and -1 or 1) * b
        if not RB.isTop(x + dx * u - dy * v, y + dy * u + dx * v, z, top) then return false end
    end
    for i = 0, nu do
        for k = 0, nv do
            local u, v = a * (i / nu * 2 - 1), b * (k / nv * 2 - 1)
            if not RB.isTop(x + dx * u - dy * v, y + dy * u + dx * v, z, top) then return false end
        end
    end
    return true
end

-- The furniture a picture lies on: that of all tiles it reaches over.
local function thingsUnder(x, y, dx, dy, a, b, z, top)
    local ex, ey = math.abs(dx) * a + math.abs(dy) * b, math.abs(dy) * a + math.abs(dx) * b
    local list = {}
    for ty = floor(y - ey), floor(y + ey) do
        for tx = floor(x - ex), floor(x + ex) do
            local box = RB.tile(tx, ty, z).box
            if box and box.on and math.abs(box.top - top) <= 0.03 then list[#list + 1] = { x = tx, y = ty, kind = Floor.THING, name = box.on } end
        end
    end
    return list
end

-- A mark lying at (x, y), pointing along (dx, dy). along: half its length; the size and direction are the nearest there are.
local function lay(name, tile, x, y, along, dx, dy, height, born, shape)
    local def = MARKS[name]
    local size, half, across = Floor.size(name, along)
    local dir
    dir, dx, dy = Floor.direction(name, dx, dy)
    if not height then x, y = Floor.toPixel(x, y) end
    if not shape then
        local n = Floor.shapes(name)
        if not recent[name] then recent[name] = {} end
        if def.small or n < 6 then shape = Shapes.fresh(recent[name], n) else shape = shapeApart(name, tile, x, y, n) end
    end
    local m = { kind = def.sheet, turned = name, size = size, shape = shape, dir = dir, look = def.cells and def.cells[shape + 1] or def.first + shape, small = def.small == true, tile = tile, x = x, y = y,
        along = half, across = across, dx = dx, dy = dy, flip = 1, height = height, born = born }
    -- It has its final look from the moment it lands: blood on the floor does not spread or change any more until it dries.
    m.appear = 0
    if height then m.onto = thingsUnder(x, y, dx, dy, half, across, tile.z, height - tile.z) end
    RB.setTimes(m, m.small)
    if name == "seam" then return Store.add(m) end      -- runs along with the puddle
    return settle(m)
end

-- A mark on top of furniture, nil if there is no room for it. It is never over the edge: it is moved a little to where it fits, or a smaller one takes its place.
local SMALLER = { speck = { "drop", 0.15 }, streak = { "drop", 0.1 }, line = { "tear", 0.085 }, blot = { "dust", 0.14 }, dust = { "dot", 0.066 }, tear = { "dot", 0.066 }, drop = { "dot", 0.066 }, dot = { "dot", 0.04 } }
local FAR = { 0, 0.07, 0.14, 0.22 }
local function layOn(tile, name, along, x, y, dx, dy, height, born)
    local z, top = tile.z, height - tile.z
    for _ = 1, 4 do
        local _, a, b = Floor.size(name, along)
        local _, ux, uy = Floor.direction(name, dx, dy)
        for r = 1, #FAR do
            for k = 0, r == 1 and 0 or 7 do
                local px, py = x + cos(k * PI / 4) * FAR[r], y + sin(k * PI / 4) * FAR[r]
                if fits(px, py, ux, uy, a, b, z, top) then return lay(name, RB.tile(floor(px), floor(py), z), px, py, along, dx, dy, height, born) end
            end
        end
        local less = SMALLER[name]
        if not less or name == "dot" and along <= 0.04 then return nil end
        name, along = less[1], less[2]
    end
    return nil
end

-- Puts back a mark from a save.
function Drops.restore(name, m)
    local def = MARKS[name]
    if not def then return end
    m.kind, m.turned, m.flip = def.sheet, name, 1
    if def.cells then
        m.shape = 0
        for i = 1, #def.cells do if def.cells[i] == m.look then m.shape = i - 1 end end
        m.look = def.cells[m.shape + 1]
    else
        m.shape = max(0, min(Floor.shapes(name) - 1, m.look - def.first))
        m.look = def.first + m.shape
    end
    m.size, m.along, m.across = Floor.size(name, m.along)
    m.dir, m.dx, m.dy = Floor.direction(name, m.dx, m.dy)
    if not m.height then m.x, m.y = Floor.toPixel(m.x, m.y) end
    m.restored = true
    return settle(m)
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
        if not m.kept then Store.remove(m) end
        return false
    end
    return true
end

-- A small drop lying on the floor. It flew along (vx, vy); height: lies on furniture.
local function addSpot(tile, x, y, size, vx, vy, height)
    if not height and not shows(tile) then return end
    local speed = sqrt(vx * vx + vy * vy)
    local long = speed > 1.1
    local r = RB.rnd(0.10, 0.17) * size
    local pool = not height and RB.Pools.at(x, y, tile.z)
    if pool and not RB.Pools.isDry(pool) then return end   -- it melts into the wet puddle
    if Drops.melt(tile, nil, x, y, 0) then return end
    local dx, dy
    if long then dx, dy = vx / speed, vy / speed else dx, dy = anyWay() end
    local along = long and r * min(1.7, 1.05 + speed * 0.12) or r
    -- what finds no room on top falls to the floor
    if height and layOn(tile, long and "streak" or "drop", along, x, y, dx, dy, height) then return end
    x, y = RB.keepOff(tile, x, y, r * 0.6)
    local m = lay(long and "streak" or "drop", tile, x, y, along, dx, dy)
    m.over = pool ~= nil
end

-- The same from a blow with something blunt: small drops most of all, fine dust, some with a tail, now and then a blot, and never the shape or the
-- kind that lies beside it. how: "few" are the small ones of a wound that drips and of a
-- first blow, without blots, "last" is the deadly blow, with more of them. A number: a line of that half length, along the way it flew;
-- less than 0: one of the last blow, which must be seen however much lies there.
local lastDab, sameDab = nil, 0
local function addDab(tile, x, y, vx, vy, height, how)
    if not height and not shows(tile) then return end
    local pool = not height and RB.Pools.at(x, y, tile.z)
    if pool and not RB.Pools.isDry(pool) then return end
    local speed, few = sqrt(vx * vx + vy * vy), how == "few"
    local line = type(how) == "number" and speed > 0.01
    if not (line and how < 0) and Drops.melt(tile, nil, x, y, 0) then return end
    if line then
        how = math.abs(how)
        if height and layOn(tile, "line", how, x, y, vx / speed, vy / speed, height) then return end
        x, y = RB.keepOff(tile, x, y, how * 0.5)
        local m = lay("line", tile, x, y, how, vx / speed, vy / speed, nil, nil, shapeApart("line", tile, x, y, Floor.shapes("line")))
        m.over = pool ~= nil
        return
    end
    local name, along
    for _ = 1, 3 do
        local k = RB.rnd(0, 1)
        if k < 0.42 then name, along = "dot", RB.chance(0.55) and 0.04 or 0.066
        elseif k < (few and 0.58 or 0.64) then name, along = "dust", RB.chance(0.6) and 0.14 or 0.21
        elseif few or k < (how == "last" and 0.8 or 0.93) then name, along = "tear", RB.chance(0.6) and 0.085 or 0.13
        else name, along = "blot", RB.chance(0.6) and 0.15 or 0.205 end
        -- what falls straight down has no tail
        if name == "tear" and speed < 0.35 then name, along = "dot", 0.066 end
        if name ~= lastDab or name == "dot" and sameDab < 2 then break end
    end
    sameDab, lastDab = name == lastDab and sameDab + 1 or 0, name
    local dx, dy = anyWay()
    if name == "tear" then
        local a = math.atan2(vy, vx) + RB.bell() * 0.7
        dx, dy = cos(a), sin(a)
    end
    if height and layOn(tile, name, along, x, y, dx, dy, height) then return end
    x, y = RB.keepOff(tile, x, y, along * 0.6)
    local m = lay(name, tile, x, y, along, dx, dy, nil, nil, shapeApart(name, tile, x, y, Floor.shapes(name)))
    m.over = pool ~= nil
end

-- One that fell there by itself.
function Drops.dab(x, y, tz)
    local tile = RB.tile(floor(x), floor(y), tz)
    if tile.solid then addDab(tile, x, y, 0, 0, nil, "few") end
end

-- A small blot on the floor, without a drop that flew there.
function Drops.mark(x, y, tz, size)
    local tile = RB.tile(floor(x), floor(y), tz)
    if tile.solid then addSpot(tile, x, y, size, 0, 0) end
end

-- A scatter of fine dots, thinning out along (dx, dy).
function Drops.speck(x, y, tz, dx, dy, born)
    local tile = RB.tile(floor(x), floor(y), tz)
    if not tile.solid or not shows(tile) or Drops.melt(tile, nil, x, y, 0) then return end
    lay("speck", tile, x, y, 0.31, dx, dy, nil, born)
end

-- What of a burst comes down on furniture: a scatter of dots and some drops and streaks on top of it. The burst itself lies on the floor, also under the table.
local HIGHEST = 0.45      -- blood of a burst does not get on top of anything higher
local function onThings(home, x, y, dx, dy, born)
    local last = nil
    for i = -1, 1 do
        local px, py = x + dx * i * 0.5, y + dy * i * 0.5
        local tile = RB.tile(floor(px), floor(py), home.z)
        local b = tile.box
        if b and b.on and tile ~= last and b.top < HIGHEST and (tile == home or not RB.blocked(home, tile) or Shapes.reach(home, tile.x, tile.y)) then
            last = tile
            local height = tile.z + b.top
            if RB.chance(0.7) and not Drops.melt(tile, nil, px, py, 0) then layOn(tile, "speck", 0.31, px, py, dx, dy, height, born) end
            for _ = 1, 1 + ZombRand(3) do
                if not Drops.melt(tile, nil, px, py, 0) then
                    local long = RB.chance(0.5)
                    layOn(tile, long and "streak" or "drop", long and RB.rnd(0.12, 0.2) or RB.rnd(0.08, 0.15), px + RB.bell() * 0.5, py + RB.bell() * 0.5, dx + RB.bell() * 0.4, dy + RB.bell() * 0.4, height, born)
                end
            end
        end
    end
end

-- A drop that flew against the side of furniture: it comes down in front of it. On the side itself it would hang in the air, for all marks lie as if on the floor.
local function atFoot(p, h)
    local x, y = h.x + (h.axis == 1 and 0.1 or 0), h.y + (h.axis == 2 and 0.1 or 0)
    local tile = RB.tile(floor(x), floor(y), h.tile.z)
    if not tile.solid or tile.box and tile.box.closed or RB.blocked(h.tile, tile) and tile ~= h.tile then return end
    if p.dab then addDab(tile, x, y, 0, 0, nil, "few") else addSpot(tile, x, y, p.size, 0, 0) end
end

local CROWDED = 14    -- large marks lying over each other on the same place

-- A part of what a hit leaves on the floor: a fan of blots, streaks and dots with its middle at (x, y), pointing along (dx, dy).
-- name: "burst" near the wound, "spray" further out. home: the tile the blood comes from.
function Drops.fan(name, home, x, y, dx, dy, born)
    local tile = RB.tile(floor(x), floor(y), home.z)
    if not (tile.solid or tile.water) then tile = RB.groundBelow(x, y, home.z) end
    if not tile then return end
    if tile.water then
        if RB.chance(0.5) then Drops.cloud(x, y, tile.z, 1.2) end
        return
    end
    -- On a spot that is covered with blood already the new marks take the place of the lowest ones.
    local c = Store.chunk(floor(x / 8), floor(y / 8), tile.z)
    if c then
        local n, old = 0, nil
        for i = 1, #c.marks do
            local m = c.marks[i]
            if m.turned == name and not m.gone and (m.x - x) * (m.x - x) + (m.y - y) * (m.y - y) < 0.16 then
                n = n + 1
                old = old or m
            end
        end
        if n >= CROWDED then Store.remove(old) end
    end
    lay(name, tile, x, y, 1, dx, dy, nil, born)
    onThings(home, x, y, dx, dy, born)
end

-- A large splash on the floor. It stays when it is dry.
function Drops.splash(x, y, tz, dx, dy)
    local tile = RB.tile(floor(x), floor(y), tz)
    if tile.solid then lay("splash", tile, x, y, 0.31, dx, dy) end
end

-- A short smear of a body that slides over the floor along (dx, dy).
function Drops.smear(x, y, tz, dx, dy)
    local tile = RB.tile(floor(x), floor(y), tz)
    if not tile.solid or not shows(tile) or Drops.melt(tile, nil, x, y, 0) then return end
    lay("streak", tile, x + RB.bell() * 0.1, y + RB.bell() * 0.1, RB.rnd(0.18, 0.23), dx, dy)
end

-- A tongue of a puddle that follows a joint of the floor. It dries together with the puddle.
function Drops.seam(x, y, tz, dx, dy, length, pool)
    local tile = RB.tile(floor(x), floor(y), tz)
    if not tile.solid then return end
    local m = lay("seam", tile, x + dx * length * 0.4, y + dy * length * 0.4, length, dx, dy, nil, pool.born + pool.grow * RB.rnd(0.55, 0.8))
    m.appear, m.dry = pool.grow * 0.5, pool.dry * RB.rnd(0.3, 0.6)
end

-- Blood spreading in water.
function Drops.cloud(x, y, tz, size)
    local m = { kind = "cloud", tile = RB.tile(floor(x), floor(y), tz), x = x, y = y, along = 1, across = 1, look = Shapes.pick(Shapes.sheets.mist), small = false,
        size = size, life = RB.rnd(4, 7) }
    RB.setTimes(m, false)
    Store.add(m)
end

local function layFlesh(p, tile, x, y, height)
    if height and not fits(x, y, 1, 0, 0.1, 0.09, tile.z, height - tile.z) then height = nil end
    if not height then x, y = RB.keepOff(tile, x, y, 0.08) end
    lay("flesh", tile, x, y, 0.1, 1, 0, height, nil, p.look)
end

-- The images of a mark on the floor.
function Drops.pieces(m)
    if not m.pieces then
        if not m.tile.square then return nil end
        m.pieces = Shapes.onFloor(m.tile, m.x, m.y, m.along, m.across, m.dx, m.dy, m.flip, m.height)
    end
    return m.pieces
end

---------------------------------------------------------------- landing

local function arrive(p)
    local h = p.hit
    local what, tile = h.what, h.tile
    if what == "gone" then return end
    if p.kind == "flesh" then
        if what == "top" then layFlesh(p, tile, h.x, h.y, tile.box and tile.box.on and h.z or nil)
        elseif what ~= "water" then
            local ground = tile.solid and tile or RB.groundBelow(h.x, h.y, tile.z)
            if ground and ground.solid then layFlesh(p, ground, h.x, h.y) end
        end
    elseif what == "water" then
        if p.role ~= "show" then Drops.cloud(h.x, h.y, tile.z, 0.6) end
    elseif what == "person" then RB.stainCharacter(h.who, h.z)
    elseif what == "vehicle" then RB.stainVehicle(h.who, h.x, h.y, h.z)
    elseif p.role == "show" then return
    elseif what == "floor" or what == "top" then
        -- where the shape of a thing is not known (other mods) the blood goes on down to the floor
        local height = what == "top" and tile.box and tile.box.on and h.z or nil
        if what == "top" and not height and not tile.solid then return end
        if p.dab then addDab(tile, h.x, h.y, p.vx, p.vy, height, p.dab) else addSpot(tile, h.x, h.y, p.size, p.vx, p.vy, height) end
    elseif what == "face" and h.thing then
        atFoot(p, h)
    elseif what == "face" and RB.wallsEnabled() and RB.chance(RB.wallAmount()) then
        local along = h.axis == 1 and p.vy or p.vx
        local up = (p.vz - 2 * Path.FALL * h.t) * Shapes.METRES
        local angle = nil
        if along * along + up * up > 2.2 then angle = math.atan2(up, along) end
        RB.Faces.drop(h, p.size * (h.small and 0.6 or 1), h.small and 0 or p.volume, angle)
    end
end

function Drops.update()
    -- with no time left: none in the frame of the shot itself, and then a little fewer than usual
    local late = RB.isLate()
    local budget = late and TRACES - 2 or TRACES
    local i = 1
    while i <= #air do
        local p = air[i]
        local age = RB.now - p.born
        local done = false
        if p.kind == "bit" or p.kind == "flesh" then
            if not p.traced and (budget > 0 or age > 0.1) and not (late and age <= 0) then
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
