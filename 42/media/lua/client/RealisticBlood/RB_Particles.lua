-- Drops in the air and the marks they leave. Distances are in tiles (about 1 m), heights in floor
-- levels (about 2.45 m), speeds per second.
require "RealisticBlood/RB_Faces"

local RB = RealisticBlood
local Drops = {}
RB.Drops = Drops

local GRAVITY = 4.0      -- 9.8 m/s2 in levels
local PI2 = math.pi * 2
local floor, abs, sqrt, min, max, ceil, atan2 =
    math.floor, math.abs, math.sqrt, math.min, math.max, math.ceil, math.atan2

-- The character that is bleeding now: its own drops do not stain it.
Drops.source = nil

local air = {}
local spots = {}
local spotTimer = 0

Drops.air = function() return air end
Drops.spots = function() return spots end

-- size: about 1 for a normal drop, 0.5 for mist. flesh: true for a bit of tissue.
-- volume: blood given to the floor on landing.
function Drops.add(x, y, z, vx, vy, vz, size, volume, flesh)
    if #air >= RB.limits().particles then return end
    local tile = RB.tile(floor(x), floor(y), floor(z + 0.001))
    air[#air + 1] = {
        x = x, y = y, z = z, vx = vx, vy = vy, vz = vz, size = size, volume = volume or 0,
        flesh = flesh or false, look = ZombRand(3), tile = tile, ground = RB.groundBelow(x, y, z),
        age = 0, bounced = false, home = tile, source = Drops.source, fromX = x, fromY = y,
    }
end

-- Marks lying on one tile are limited, or standing under a bleeding zombie would paint it all over.
local function crowded(tile)
    tile.spotN = (tile.spotN or 0) + 1
    return tile.spotN > 30 + 60 * RB.tileLimit()
end

local function addSpot(d, tile, x, y, z, onObject)
    if crowded(tile) then return end
    local speed = sqrt(d.vx * d.vx + d.vy * d.vy)
    local scale = d.size * RB.rnd(0.75, 1.25)
    local long = not d.flesh and speed > 1.3
    local dir = 0
    if long then dir = floor(atan2(d.vy, d.vx) / PI2 * 16 + 16.5) % 16 end
    RB.Fluid.changes = RB.Fluid.changes + 1
    if not onObject then x, y = RB.keepOff(tile, x, y, long and 0.13 * scale or 0.07 * scale) end
    spots[#spots + 1] = {
        wash = 0, x = x, y = y, z = z, tile = tile, born = RB.now, scale = scale, flesh = d.flesh,
        mat = not onObject and tile.mat or nil, long = long, dir = dir, stretch = min(1.5, 0.8 + speed * 0.1), look = long and 0 or ZombRand(4),
        onObject = onObject,
    }
end

-- A small blot on the floor, without a drop that flew there.
function Drops.mark(x, y, tz, size)
    local tile = RB.tile(floor(x), floor(y), tz)
    if not tile.solid or crowded(tile) or RB.Fluid.volumeAt(x, y, tz) > 0.2 then return end
    local r = 0.07 * size
    x, y = RB.keepOff(tile, x, y, r)
    RB.Fluid.changes = RB.Fluid.changes + 1
    spots[#spots + 1] = { x = x, y = y, z = RB.floorHeight(tile, x, y), tile = tile, born = RB.now, scale = size, flesh = false,
        mat = tile.mat, long = false, dir = 0, stretch = 1, look = ZombRand(4), wash = 0 }
end

-- A drop on top of furniture. Near an edge that faces the camera it can run over it.
local function landOnTop(d, tile, box, z)
    addSpot(d, tile, d.x, d.y, z, true)
    if d.flesh or d.size < 0.7 or not RB.wallsEnabled() then return end
    local x1, y1 = tile.x + box.x1, tile.y + box.y1
    local toEast, toSouth = x1 - d.x, y1 - d.y
    if min(toEast, toSouth) > 0.16 then return end
    local east = toEast < toSouth
    RB.Faces.add({ tile = tile, axis = east and 1 or 2, x = east and x1 or d.x, y = east and d.y or y1, z = z,
        bottom = tile.z + max(0, box.low), size = d.size * 0.6, volume = d.volume + 0.02, along = 0, up = 0,
        rough = box.rough, drip = box.low > 0 })
end

local function land(d, tile, z)
    local x, y = d.x, d.y
    if tile.water then
        spots[#spots + 1] = { x = x, y = y, z = z, tile = tile, born = RB.now, wash = 0, scale = d.size, cloud = true, look = ZombRand(4) }
        return
    end
    -- Drops leave marks only. A puddle comes from a dead body and from nothing else.
    if d.flesh or RB.Fluid.volumeAt(x, y, tile.z) < 0.2 then addSpot(d, tile, x, y, z, false) end
end

-- A drop meets an upright surface at (x, y). axis 1 looks east, axis 2 looks south. o: bottom, rough,
-- wall, drip, hang (blood that runs down stops there), top, from and to (ends of the surface).
local function stick(d, tile, axis, x, y, o)
    if not RB.wallsEnabled() then return end
    local amount = RB.wallAmount()
    if amount < 1 and not RB.chance(amount) then return end
    -- Close to the wound the blood hits in big splashes, further away in single drops.
    local distance = sqrt((x - d.fromX) * (x - d.fromX) + (y - d.fromY) * (y - d.fromY))
    local near = max(0.65, min(2, 2.1 - distance * 0.6))
    local copies = (amount > 1 and RB.chance(amount - 1)) and 2 or 1
    for i = 1, copies do
        local size = d.size * near * (o.scale or 1) * (i == 1 and 1 or 0.6)
        local side, z = i == 1 and 0 or RB.rnd(-0.12, 0.12), d.z + (i == 1 and 0 or RB.rnd(-0.06, 0.06))
        RB.Faces.add({ tile = tile, axis = axis, x = axis == 1 and x or x + side, y = axis == 1 and y + side or y,
            z = max(o.bottom + 0.01, min(z, (o.top or 99) - 0.03 * size)), bottom = o.bottom, size = size,
            volume = o.scale and 0 or (d.volume + d.size * 0.015) * near, along = axis == 1 and d.vy or d.vx, up = d.vz,
            rough = o.rough, wall = o.wall, drip = o.drip, hang = o.hang, from = o.from, to = o.to, reach = 0.09 * size })
    end
end

-- Checks the furniture or tree of a tile. Returns true when the drop ended there.
local function hitBox(d, tile, box, nx, ny, oldZ)
    local x0, x1, y0, y1 = tile.x + box.x0, tile.x + box.x1, tile.y + box.y0, tile.y + box.y1
    if nx <= x0 or nx >= x1 or ny <= y0 or ny >= y1 then return false end
    local top = tile.z + box.top
    if d.z > top then return false end
    if oldZ >= top then
        d.x, d.y = nx, ny
        landOnTop(d, tile, box, top)
        return true
    end
    if d.z < tile.z + box.low then return false end   -- flies under the table top
    if d.vx < 0 and d.x >= x1 then
        stick(d, tile, 1, x1, ny, { bottom = tile.z + max(0, box.low), rough = box.rough, drip = box.low > 0, top = top, from = y0, to = y1 })
        return not d.flesh
    elseif d.vy < 0 and d.y >= y1 then
        stick(d, tile, 2, nx, y1, { bottom = tile.z + max(0, box.low), rough = box.rough, drip = box.low > 0, top = top, from = x0, to = x1 })
        return not d.flesh
    end
    d.blockedByBox = true   -- a side the camera cannot see: the drop just falls down along it
    return false
end

local MESH_CATCH = 0.14   -- share of drops that stay on the posts and wires of a see-through fence

-- True if the same kind of wall goes on past the corner of a tile.
local function wallGoesOn(tile, dx, dy, axis)
    local a = RB.tile(tile.x + dx, tile.y + dy, tile.z)
    local b = axis == 1 and RB.tile(a.x - 1, a.y, a.z) or RB.tile(a.x, a.y - 1, a.z)
    local edge = RB.edge(a, b)
    return edge ~= nil and not edge.mesh
end

-- A drop reaches the side of its tile. Returns nil if it flies on, "stop" if it is held back, "gone" if
-- it stuck. (x, y) is the point it is heading for; axis 1 = the side it crosses is west or east.
local function crossEdge(d, tile, other, axis, x, y)
    local edge = RB.edge(tile, other)
    if not edge then return nil end
    local h = d.z - tile.z
    if h > edge.top then return nil end
    local along = axis == 1 and y - tile.y or x - tile.x
    along = max(0, min(1, along))
    -- Only the faces that look east and south can be seen, that is the ones hit while flying west or north.
    local seen = (axis == 1 and d.vx or d.vy) < 0
    local fx, fy = axis == 1 and tile.x + 0.03 or x, axis == 1 and y or tile.y + 0.03
    if edge.mesh then
        if d.flesh or not RB.chance(MESH_CATCH) then return nil end
        if seen then
            -- posts stand at the ends of a fence section
            if axis == 1 then fy = tile.y + (along < 0.5 and 0.04 or 0.96) else fx = tile.x + (along < 0.5 and 0.04 or 0.96) end
            stick(d, tile, axis, fx, fy, { bottom = tile.z, rough = true, top = tile.z + edge.top, scale = 0.45 })
        end
        return "gone"
    end
    local inHole = RB.inHole(edge, along, h)
    if inHole and edge.hole == "open" then return nil end
    if d.flesh or not seen then return "stop" end
    local from, to, bottom, hang = nil, nil, tile.z, false
    if edge.wall then
        local start = axis == 1 and tile.y or tile.x
        from, to = start, start + 1
        if wallGoesOn(tile, axis == 1 and 0 or -1, axis == 1 and -1 or 0, axis) then from = start - 1 end
        if wallGoesOn(tile, axis == 1 and 0 or 1, axis == 1 and 1 or 0, axis) then to = start + 2 end
        -- Over an empty window the run ends at its upper frame.
        if edge.hole == "open" and h >= RB.HOLE_HIGH and along > 0.12 and along < 0.88 then
            bottom, hang = tile.z + RB.HOLE_HIGH + 0.02, true
        elseif edge.hole == "open" and h > 0.25 then
            if along <= 0.18 then to = start + 0.18 elseif along >= 0.82 then from = start + 0.82 end
        end
    end
    stick(d, tile, axis, fx, fy, { bottom = bottom, rough = tile.outside or not edge.wall, wall = edge.wall, hang = hang,
        top = edge.top < 1 and tile.z + edge.top or tile.z + 0.97, from = from, to = to })
    return "gone"
end

local function hitCharacter(d, tile)
    for i = 1, #tile.people do
        local chr = tile.people[i]
        if chr ~= d.source and not chr:isOnFloor() then
            local dx, dy, h = d.x - chr:getX(), d.y - chr:getY(), d.z - chr:getZ()
            if h > 0 and h < 0.72 and dx * dx + dy * dy < 0.04 then
                RB.stainCharacter(chr, h)
                return true
            end
        end
    end
    return false
end

-- Moves one drop by dt. Returns false when it is gone.
local function move(d, dt)
    local drag = max(0, 1 - dt * (d.flesh and 0.5 or 0.9 / d.size))
    d.vx, d.vy = d.vx * drag, d.vy * drag
    d.vz = d.vz - GRAVITY * dt
    local oldZ = d.z
    local nx, ny = d.x + d.vx * dt, d.y + d.vy * dt
    d.z = d.z + d.vz * dt
    local tile = d.tile

    local tx = floor(nx)
    if tx ~= tile.x then
        local other = RB.tile(tx, tile.y, tile.z)
        local result = crossEdge(d, tile, other, 1, nx, ny)
        if result == "gone" then return false end
        if result == "stop" then
            nx = d.x
            d.vx = -d.vx * 0.08
            d.vy = d.vy * 0.3
            ny = d.y
        else
            tile = other
        end
    end
    local ty = floor(ny)
    if ty ~= tile.y then
        local other = RB.tile(tile.x, ty, tile.z)
        local result = crossEdge(d, tile, other, 2, nx, ny)
        if result == "gone" then return false end
        if result == "stop" then
            ny = d.y
            d.vy = -d.vy * 0.08
            d.vx = d.vx * 0.3
        else
            tile = other
        end
    end
    if tile.box and tile ~= d.home then
        if hitBox(d, tile, tile.box, nx, ny, oldZ) then return false end
        if d.blockedByBox then
            d.blockedByBox = false
            nx, ny = d.x, d.y
            d.vx, d.vy = 0, 0
            tile = d.tile
        end
    end
    d.x, d.y = nx, ny
    if not d.flesh and d.z < tile.z + 0.75 then
        RB.occupants(tile)
        if tile.people and hitCharacter(d, tile) then return false end
        if tile.vehicle and d.z < tile.z + 0.55 and tile.vehicle:isInBounds(nx, ny) then
            RB.stainVehicle(tile.vehicle, nx, ny, d.z)
            return false
        end
    end
    if tile ~= d.tile then
        d.tile = tile
        d.ground = RB.groundBelow(nx, ny, max(oldZ, d.z, tile.z))
    end

    local ground = d.ground
    if not ground then
        d.age = d.age + dt
        return d.age < 1.5
    end
    local z = RB.floorHeight(ground, nx, ny)
    if d.z <= z + 0.005 then
        if d.flesh and not d.bounced and d.vz < -0.8 then
            d.bounced = true
            d.z = z + 0.01
            d.vz = -d.vz * 0.25
            d.vx, d.vy = d.vx * 0.45, d.vy * 0.45
            return true
        end
        land(d, ground, z)
        return false
    end
    d.age = d.age + dt
    return d.age < 6
end

-- Shortens a list to its first n entries.
local function cut(list, n)
    for i = #list, n + 1, -1 do list[i] = nil end
end

local function removeOldSpots()
    local over = #spots - RB.limits().spots
    local wash = RB.raining and RB.washing(1) or 0
    local n, count = 0, #spots
    for i = 1, count do spots[i].tile.spotN = 0 end
    for i = 1, count do
        local s = spots[i]
        if wash > 0 and s.tile.outside then s.wash = s.wash + wash end
        if i <= over then
            -- The oldest marks make room; a few of them stay in the save as the game's own floor blood.
            if not s.onObject and not s.flesh and not s.cloud and RB.chance(0.1) then RB.stain(s.x, s.y, s.z, 1) end
        elseif s.wash < 1 and Drops.spotAlpha(s) > 0 then
            n = n + 1
            spots[n] = s
            s.tile.spotN = s.tile.spotN + 1
        end
    end
    cut(spots, n)
    if n ~= count then RB.removed = RB.removed + 1 end
end

-- Puts back a mark from the save.
function Drops.restore(s) spots[#spots + 1] = s end

function Drops.spotAlpha(s)
    if s.cloud then return max(0, 1 - (RB.now - s.born) / 7) end
    return max(0, 1 - s.wash) * RB.dryAlpha(s.born)
end

function Drops.update(dt)
    if #air > 0 then
        local n, count = 0, #air
        for i = 1, count do
            local d = air[i]
            local steps = min(6, max(1, ceil(max(abs(d.vx), abs(d.vy)) * dt / 0.4)))
            local alive = true
            for _ = 1, steps do
                alive = move(d, dt / steps)
                if not alive then break end
            end
            if alive then
                n = n + 1
                air[n] = d
            end
        end
        cut(air, n)
    end
    spotTimer = spotTimer + dt
    if spotTimer > 1 then
        spotTimer = 0
        if #spots > 0 then removeOldSpots() end
    end
end

-- A cone of drops along a direction. o: n, spread (radians), v0, v1 (speed), up0, up1 (upward speed),
-- size0, size1, volume.
function Drops.spray(x, y, z, dx, dy, o)
    local base = atan2(dy, dx)
    for _ = 1, o.n do
        local a = base + RB.bell() * o.spread
        local v = RB.rnd(o.v0, o.v1) * RB.range()
        Drops.add(x + RB.rnd(-0.04, 0.04), y + RB.rnd(-0.04, 0.04), z + RB.rnd(-0.03, 0.03),
            math.cos(a) * v, math.sin(a) * v, RB.rnd(o.up0, o.up1), RB.rnd(o.size0, o.size1), o.volume)
    end
end

function Drops.reset()
    air, spots = {}, {}
    spotTimer = 0
end
