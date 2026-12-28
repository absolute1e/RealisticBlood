-- Drops in the air and the marks they leave on the floor. Distances are in tiles (about 1 m), heights in floor
-- levels (about 2.45 m), speeds per second.
require "RealisticBlood/RB_Faces"

local RB = RealisticBlood
local Shapes = RB.Shapes
local Drops = {}
RB.Drops = Drops

local GRAVITY = 4.0      -- 9.8 m/s2 in levels
local PI = math.pi
local floor, abs, sqrt, min, max, ceil, atan2, cos, sin =
    math.floor, math.abs, math.sqrt, math.min, math.max, math.ceil, math.atan2, math.cos, math.sin

-- The character that is bleeding now: its own drops do not stain it.
Drops.source = nil

local air = {}
local spots = {}
local spotTimer = 0

Drops.air = function() return air end
Drops.spots = function() return spots end

-- size: about 1 for a normal drop. volume: blood that can run down a wall. role: nil for a plain drop,
-- "flesh" for a bit of tissue, "splash" and "speck" for blood that leaves a large splash or fine dots where it lands.
function Drops.add(x, y, z, vx, vy, vz, size, volume, role)
    if #air >= RB.limits().drops then return nil end
    local tile = RB.tile(floor(x), floor(y), floor(z + 0.001))
    local d = {
        x = x, y = y, z = z, vx = vx, vy = vy, vz = vz, size = size, volume = volume or 0, role = role,
        flesh = role == "flesh", look = ZombRand(role == "flesh" and 3 or 16), tile = tile, ground = RB.groundBelow(x, y, z),
        age = 0, bounced = false, home = tile, source = Drops.source, fromX = x, fromY = y, at = RB.now,
    }
    air[#air + 1] = d
    return d
end

---------------------------------------------------------------- marks on the floor

-- Marks lying on one tile are limited, or standing under a bleeding zombie would paint it all over.
local function crowded(tile, weight)
    tile.spotN = (tile.spotN or 0) + (weight or 1)
    return tile.spotN > 14 + 34 * RB.tileLimit()
end

local function store(s, small)
    s.flip = RB.chance(0.5) and 1 or -1
    s.dx, s.dy = s.dx or 1, s.dy or 0
    RB.setTimes(s, small)
    s.added = RB.now
    spots[#spots + 1] = s
    return s
end

local function anyWay()
    local a = RB.rnd(-PI, PI)
    return cos(a), sin(a)
end

-- Whether a small mark shows on this floor at all. In grass most drops are lost between the blades.
local function shows(tile) return tile.mat.marks >= 0.9 or RB.chance(tile.mat.marks) end

-- A small drop lying on the floor. It flew along (vx, vy); height: lies on furniture.
local function addSpot(tile, x, y, size, vx, vy, height)
    if crowded(tile) or not shows(tile) then return end
    local speed = sqrt(vx * vx + vy * vy)
    local long = speed > 1.1
    local r = RB.rnd(0.10, 0.17) * size
    local dx, dy
    if long then dx, dy = vx / speed, vy / speed else dx, dy = anyWay() end
    local pool = not height and RB.Pools.at(x, y, tile.z)
    if pool and not RB.Pools.isDry(pool) then return end   -- it melts into the wet puddle
    if not height then x, y = RB.keepOff(tile, x, y, r * 0.6) end
    store({ kind = "spot", x = x, y = y, tile = tile, height = height, along = long and r * min(1.7, 1.05 + speed * 0.12) or r,
        across = r * RB.rnd(0.8, 1), dx = dx, dy = dy, over = pool ~= nil,
        look = long and Shapes.pick(Shapes.sheets.spot, 8, 15) or Shapes.pick(Shapes.sheets.spot, 0, 7) }, true)
end

-- A small blot on the floor, without a drop that flew there.
function Drops.mark(x, y, tz, size)
    local tile = RB.tile(floor(x), floor(y), tz)
    if tile.solid then addSpot(tile, x, y, size, 0, 0) end
end

-- A scatter of fine dots, stretched and thinning out along (dx, dy). size: length in tiles.
function Drops.speck(x, y, tz, dx, dy, size, wide, born)
    local tile = RB.tile(floor(x), floor(y), tz)
    if not tile.solid or crowded(tile, 2) or not shows(tile) then return end
    store({ kind = "speck", x = x, y = y, tile = tile, along = size / 2, across = size / 2 * (wide or RB.rnd(0.5, 0.75)), dx = dx, dy = dy,
        born = born, look = Shapes.pick(Shapes.sheets.speck) }, true)
end

-- A large splash on the floor. It stays when it is dry.
function Drops.splash(x, y, tz, dx, dy, size)
    local tile = RB.tile(floor(x), floor(y), tz)
    if not tile.solid or crowded(tile, 3) then return end
    store({ kind = "wall", x = x, y = y, tile = tile, along = size / 2, across = size / 2 * RB.rnd(0.7, 0.95), dx = dx, dy = dy,
        look = Shapes.pick(Shapes.sheets.wall) }, false)
end

-- A tongue of a puddle that follows a joint of the floor. It dries together with the puddle.
function Drops.seam(x, y, tz, dx, dy, length, pool)
    local tile = RB.tile(floor(x), floor(y), tz)
    if not tile.solid then return end
    local s = store({ kind = "spot", x = x + dx * length * 0.4, y = y + dy * length * 0.4, tile = tile, along = length, across = RB.rnd(0.035, 0.055),
        dx = dx, dy = dy, look = Shapes.pick(Shapes.sheets.spot, 8, 15), born = pool.born + pool.grow * RB.rnd(0.55, 0.8), appear = pool.grow * 0.5 }, false)
    s.dry = pool.dry * RB.rnd(0.3, 0.6)
end

-- Blood spreading in water.
function Drops.cloud(x, y, tz, size)
    store({ kind = "cloud", x = x, y = y, tile = RB.tile(floor(x), floor(y), tz), size = size, dx = 1, dy = 0, along = 1, across = 1,
        look = Shapes.pick(Shapes.sheets.mist), life = RB.rnd(4, 7) }, true)
end

-- A drop on top of furniture. Near an edge that faces the camera it can run over it.
local function landOnTop(d, tile, box, z)
    if d.flesh then
        store({ kind = "flesh", x = d.x, y = d.y, tile = tile, height = z, along = 0.1 * d.size, across = 0.09 * d.size, look = d.look }, false)
        return
    end
    addSpot(tile, d.x, d.y, d.size, d.vx, d.vy, z)
    if d.size < 0.7 or not RB.wallsEnabled() then return end
    local x1, y1 = tile.x + box.x1, tile.y + box.y1
    local toEast, toSouth = x1 - d.x, y1 - d.y
    if min(toEast, toSouth) > 0.16 then return end
    local east = toEast < toSouth
    RB.Faces.drop({ tile = tile, axis = east and 1 or 2, x = east and x1 or d.x, y = east and d.y or y1, z = z - 0.02,
        bottom = tile.z + max(0, box.low), top = z, rough = box.rough, drip = box.low > 0 }, d.size * 0.6, d.volume + 0.03)
end

local function land(d, tile, z)
    local x, y = d.x, d.y
    if tile.water then
        Drops.cloud(x, y, tile.z, d.role and 1.4 or 0.6)
    elseif d.flesh then
        if not crowded(tile) then
            x, y = RB.keepOff(tile, x, y, 0.08)
            store({ kind = "flesh", x = x, y = y, tile = tile, along = 0.1 * d.size, across = 0.09 * d.size, look = d.look }, false)
        end
    elseif d.role then
        local dx, dy, speed = RB.normalize(d.vx, d.vy)
        if speed < 0.05 then dx, dy = anyWay() end
        if d.role == "splash" then
            -- Far from the wound the blood has come apart: only dots are left.
            local far = (x - d.fromX) * (x - d.fromX) + (y - d.fromY) * (y - d.fromY) > 2.6
            if far or tile.mat.look == "ragged" then Drops.speck(x, y, tile.z, dx, dy, 0.7 * d.size) else Drops.splash(x, y, tile.z, dx, dy, RB.rnd(0.4, 0.6) * d.size) end
            Drops.speck(x + dx * 0.3, y + dy * 0.3, tile.z, dx, dy, RB.rnd(0.6, 0.9) * d.size)
        else
            Drops.speck(x, y, tile.z, dx, dy, RB.rnd(0.45, 0.75) * d.size)
        end
    else
        addSpot(tile, x, y, d.size, d.vx, d.vy)
    end
end

local CLOSE = 0.5   -- a wound nearer to a wall than this leaves another kind of mark

-- A drop meets an upright surface at (x, y). axis 1 looks east, axis 2 looks south. o: bottom, rough,
-- wall, drip, hang (blood that runs down stops there), top, from and to (ends of the surface).
local function stick(d, tile, axis, x, y, o)
    if not RB.wallsEnabled() then return end
    local amount = RB.wallAmount()
    if amount < 1 and not RB.chance(amount) then return end
    o.tile, o.axis, o.x, o.y = tile, axis, x, y
    o.top = o.top or 99
    o.z = max(o.bottom + 0.02, min(d.z, o.top - 0.02))
    if amount > 1 then amount = 1 + (amount - 1) * 0.5 end
    if not d.role or o.small then
        local speed = axis == 1 and d.vy or d.vx
        local up = d.vz * Shapes.METRES
        if speed * speed + up * up > 2.2 then o.angle = atan2(up, speed) end
        RB.Faces.drop(o, d.size * (o.small and 0.6 or 1) * amount, o.small and 0 or d.volume + 0.01)
        return
    end
    local distance = sqrt((x - d.fromX) * (x - d.fromX) + (y - d.fromY) * (y - d.fromY))
    if d.role == "speck" then
        o.born = max(RB.now, d.at + RB.rnd(0.28, 0.4))
        RB.Faces.speck(o, RB.rnd(0.35, 0.6) * d.size * amount)
    elseif distance < CLOSE then
        o.born = max(RB.now, d.at + 0.12)
        RB.Faces.close(o, 0.42 * d.size * amount, d.source)
    else
        -- A splash is seen a moment after the shot, also when the wall is near.
        o.born = max(RB.now, d.at + RB.rnd(0.3, 0.4))
        RB.Faces.splash(o, RB.rnd(0.42, 0.58) * d.size * amount)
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
        if d.flesh or d.role == "splash" or not RB.chance(MESH_CATCH) then return nil end
        if seen then
            -- posts stand at the ends of a fence section
            if axis == 1 then fy = tile.y + (along < 0.5 and 0.04 or 0.96) else fx = tile.x + (along < 0.5 and 0.04 or 0.96) end
            stick(d, tile, axis, fx, fy, { bottom = tile.z, rough = true, top = tile.z + edge.top, small = true })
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
    local drag = max(0, 1 - dt * (d.flesh and 0.5 or 0.9))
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
local function shorten(list, n)
    for i = #list, n + 1, -1 do list[i] = nil end
end

local function tidySpots(seconds)
    local limit = RB.limits().spots
    local over = #spots - limit
    local wash = RB.raining and RB.washing(seconds) or 0
    local n, count = 0, #spots
    for i = 1, count do spots[i].tile.spotN = 0 end
    for i = 1, count do
        local s = spots[i]
        if wash > 0 and s.tile.outside then s.wash = s.wash + wash end
        if i <= over and s.fade and not s.life then RB.hurry(s) end
        local alive = s.wash < 1 and i > count - limit * 1.4
        if s.life then alive = alive and RB.now - s.born < s.life else alive = alive and RB.stage(s) ~= false end
        if alive then
            n = n + 1
            spots[n] = s
            s.tile.spotN = s.tile.spotN + (s.kind == "speck" and 2 or s.kind == "wall" and 3 or 1)
        end
    end
    shorten(spots, n)
    if n ~= count then RB.removed = RB.removed + 1 end
end

-- The quads of a mark on the floor.
function Drops.pieces(s)
    if not s.pieces then
        if not s.tile.square then return nil end
        s.pieces = Shapes.onFloor(s.tile, s.x, s.y, s.along, s.across, s.dx, s.dy, s.flip, s.height, s.fade ~= nil or s.kind == "flesh")
    end
    return s.pieces
end

-- Puts back a mark from the save.
function Drops.restore(s)
    s.added = RB.now
    spots[#spots + 1] = s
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
        shorten(air, n)
    end
    spotTimer = spotTimer + dt
    if spotTimer > 1 then
        if #spots > 0 then tidySpots(spotTimer) end
        spotTimer = 0
    end
end

function Drops.reset()
    air, spots = {}, {}
    spotTimer = 0
end
