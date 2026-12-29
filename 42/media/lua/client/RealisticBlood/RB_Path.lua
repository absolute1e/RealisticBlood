-- The way of flying blood. It is worked out once, when the blood leaves the wound: the flight is a plain parabola, and it is
-- followed from tile to tile, past every side between two tiles, until something stops it. Everything that must
-- know what stands in the way asks here.
require "RealisticBlood/RB_Shapes"

local RB = RealisticBlood
local Path = {}
RB.Path = Path

local floor, sqrt, min, max, abs = math.floor, math.sqrt, math.min, math.max, math.abs

Path.FALL = 2         -- height lost after t seconds is FALL * t * t, in floor levels
local FALL = Path.FALL
local MESH_CATCH = 0.14   -- share of drops that stay on the posts and wires of a see-through fence
local FAR = 99999999
local LONGEST = 3         -- seconds

-- Where the flight ended. what:
--   "floor", "water"   on the ground
--   "top"              on furniture, at height z
--   "face"             on a side that can be seen: axis 1 looks east (x is fixed), axis 2 south (y is fixed). bottom, top, from, to:
--                      ends of the surface. thing: the side of furniture. wall, rough. drip: blood falls off at the bottom, hang: it stops there. small: a post or wire.
--   "back"             on a side turned away from the camera
--   "person", "vehicle"   who
--   "gone"             nowhere
function Path.newEnd()
    return { what = "gone", t = 0, x = 0, y = 0, z = 0, tile = nil, axis = 0, bottom = 0, top = 99, from = nil, to = nil,
        wall = false, rough = false, drip = false, hang = false, small = false, who = nil }
end

local function stop(r, what, t, x, y, z, tile)
    r.what, r.t, r.x, r.y, r.z, r.tile = what, t, x, y, z, tile
    return r
end

local function surface(r, axis, bottom, top, from, to, wall, rough, drip, hang, small)
    r.axis, r.bottom, r.top, r.from, r.to, r.wall, r.rough, r.drip, r.hang, r.small = axis, bottom, top, from, to, wall, rough, drip, hang, small
end

-- The wall or fence of the next tile along the wall goes on from this one.
local function goesOn(tile, dx, dy, axis)
    local side = RB.tile(tile.x + dx, tile.y + dy, tile.z)
    local behind = RB.tile(side.x - (axis == 1 and 1 or 0), side.y - (axis == 1 and 0 or 1), tile.z)
    local edge = RB.edge(side, behind)
    return edge ~= nil and edge.wall and not edge.hole
end

-- Blood wants to cross from a tile to the next one at (x, y) and height z. axis 1: over a side that runs north-south,
-- axis 2: east-west. back: it flies towards smaller x or y, and so against the side that can be seen. Returns nil if it gets through,
-- otherwise "face" or "back".
local function cross(r, tile, other, axis, back, x, y, z, solidOnly)
    local edge = RB.edge(tile, other)
    if not edge then return nil end
    local h = z - tile.z
    if h > edge.top then return nil end
    local along = max(0, min(1, axis == 1 and y - tile.y or x - tile.x))
    if edge.mesh then
        if solidOnly or not RB.chance(MESH_CATCH) then return nil end
        if not back then return "back" end
        -- posts stand at the ends of a fence section
        if axis == 1 then y = tile.y + (along < 0.5 and 0.04 or 0.96) else x = tile.x + (along < 0.5 and 0.04 or 0.96) end
        surface(r, axis, tile.z, tile.z + edge.top, nil, nil, false, true, false, false, true)
        r.x, r.y = axis == 1 and tile.x + 0.03 or x, axis == 1 and y or tile.y + 0.03
        return "face"
    end
    if edge.hole == "open" and RB.inHole(edge, along, h) then return nil end
    if not back then return "back" end
    local from, to, bottom, hang = nil, nil, tile.z, false
    local top = edge.top < 1 and tile.z + edge.top or tile.z + 0.97
    if edge.wall then
        local start = axis == 1 and tile.y or tile.x
        from, to = start, start + 1
        if goesOn(tile, axis == 1 and 0 or -1, axis == 1 and -1 or 0, axis) then from = start - 1 end
        if goesOn(tile, axis == 1 and 0 or 1, axis == 1 and 1 or 0, axis) then to = start + 2 end
        -- Around an empty window blood ends at its frame: over it, under it and beside it.
        if edge.hole == "open" then
            local over = along > 0.12 and along < 0.88
            if over and h >= RB.HOLE_HIGH then bottom, hang = tile.z + RB.HOLE_HIGH + 0.02, true
            elseif over and h <= RB.HOLE_LOW then top = tile.z + RB.HOLE_LOW
            elseif along <= 0.18 then to = start + 0.18
            elseif along >= 0.82 then from = start + 0.82 end
        end
    end
    surface(r, axis, bottom, top, from, to, edge.wall == true, tile.outside or not edge.wall, false, hang, false)
    r.x, r.y = axis == 1 and tile.x + 0.03 or x, axis == 1 and y or tile.y + 0.03
    return "face"
end

-- Furniture or a tree on a tile, flown over or against between the times t0 and t1.
local function box(r, tile, b, x, y, z, vx, vy, vz, t0, t1)
    local x0, x1, y0, y1 = tile.x + b.x0, tile.x + b.x1, tile.y + b.y0, tile.y + b.y1
    local a0, a1, side = t0, t1, 0
    if vx ~= 0 then
        local p, q = (x0 - x) / vx, (x1 - x) / vx
        if p > q then p, q = q, p end
        if p > a0 then a0, side = p, 1 end
        a1 = min(a1, q)
    elseif x <= x0 or x >= x1 then return nil end
    if vy ~= 0 then
        local p, q = (y0 - y) / vy, (y1 - y) / vy
        if p > q then p, q = q, p end
        if p > a0 then a0, side = p, 2 end
        a1 = min(a1, q)
    elseif y <= y0 or y >= y1 then return nil end
    if a0 >= a1 then return nil end
    local top, low = tile.z + b.top, tile.z + b.low
    local h = z + vz * a0 - FALL * a0 * a0
    if h >= top then
        local land = (vz + sqrt(max(0, vz * vz + 4 * FALL * (z - top)))) / (2 * FALL)
        if land < a1 then
            local lx, ly = x + vx * land, y + vy * land
            if b.round then
                -- past the edge of a round table
                local px, py = (lx - x0) / (x1 - x0) * 2 - 1, (ly - y0) / (y1 - y0) * 2 - 1
                if px * px + py * py > 1 then return nil end
            end
            return stop(r, "top", land, lx, ly, top, tile)
        end
        return nil
    end
    if side == 0 or (b.low > 0 and h < low) then return nil end
    local ex, ey = x + vx * a0, y + vy * a0
    local back
    if side == 1 then back = vx < 0 else back = vy < 0 end
    r.thing = b.on ~= nil
    surface(r, side, tile.z + max(0, b.low), top, side == 1 and y0 or x0, side == 1 and y1 or x1, false, b.rough == true, b.low > 0, false, false)
    return stop(r, back and "face" or "back", a0, side == 1 and x1 or ex, side == 1 and ey or y1, h, tile)
end

local function person(r, tile, x, y, z, vx, vy, vz, t0, t1, source)
    local v2 = vx * vx + vy * vy
    if v2 < 0.04 then return nil end
    for i = 1, #tile.people do
        local chr = tile.people[i]
        if chr ~= source and not chr:isOnFloor() then
            local cx, cy = chr:getX(), chr:getY()
            local t = ((cx - x) * vx + (cy - y) * vy) / v2
            if t >= t0 - 0.05 and t <= t1 + 0.05 and t > 0 then
                local px, py, h = x + vx * t, y + vy * t, z + vz * t - FALL * t * t
                local over = h - chr:getZ()
                if over > 0 and over < 0.72 and (px - cx) * (px - cx) + (py - cy) * (py - cy) < 0.04 then
                    r.who = chr
                    return stop(r, "person", t, px, py, over, tile)
                end
            end
        end
    end
    return nil
end

-- Follows blood that starts at (x, y, z) on the tile home with a speed in tiles and levels a second.
-- source: whom it comes from. solidOnly: leaves out people, vehicles, furniture and see-through fences. Fills r and returns it.
function Path.trace(r, home, x, y, z, vx, vy, vz, source, solidOnly)
    r.who, r.small, r.thing = nil, false, false
    local tile, t = home, 0
    local stepX, stepY = vx > 0 and 1 or -1, vy > 0 and 1 or -1
    for _ = 1, 40 do
        local tx = vx ~= 0 and max(t, (tile.x + (vx > 0 and 1 or 0) - x) / vx) or FAR
        local ty = vy ~= 0 and max(t, (tile.y + (vy > 0 and 1 or 0) - y) / vy) or FAR
        local tn = min(tx, ty)
        -- the ground under this tile
        local ground = tile
        if not (tile.solid or tile.water) then ground = RB.groundBelow(tile.x, tile.y, tile.z) end
        local tf = LONGEST
        if ground then
            local gz = ground.z
            if ground.stairs then
                local at = min(tn, t + 0.1)
                gz = RB.floorHeight(ground, max(ground.x, min(ground.x + 0.999, x + vx * at)), max(ground.y, min(ground.y + 0.999, y + vy * at)))
            end
            tf = max(t, (vz + sqrt(max(0, vz * vz + 4 * FALL * (z - gz)))) / (2 * FALL))
        end
        local te = min(tn, tf)
        if not solidOnly then
            if tile.box and (tile ~= home or tile.box.on) and box(r, tile, tile.box, x, y, z, vx, vy, vz, t, te) then return r end
            RB.occupants(tile)
            if tile.people and person(r, tile, x, y, z, vx, vy, vz, t, te, source) then return r end
            if tile.vehicle then
                local at = (t + te) / 2
                local px, py, h = x + vx * at, y + vy * at, z + vz * at - FALL * at * at
                if h < tile.z + 0.55 and tile.vehicle:isInBounds(px, py) then
                    r.who = tile.vehicle
                    return stop(r, "vehicle", at, px, py, h, tile)
                end
            end
        end
        if tf <= tn then
            if not ground then return stop(r, "gone", LONGEST, x, y, z, tile) end
            local px, py = x + vx * tf, y + vy * tf
            return stop(r, ground.water and "water" or "floor", tf, px, py, z + vz * tf - FALL * tf * tf, ground)
        end
        -- over the side to the next tile
        local px, py, pz = x + vx * tn, y + vy * tn, z + vz * tn - FALL * tn * tn
        local level = floor(pz + 0.001)
        if level < tile.z then tile = RB.tile(tile.x, tile.y, level) end
        local alongX, alongY = RB.tile(tile.x + stepX, tile.y, tile.z), RB.tile(tile.x, tile.y + stepY, tile.z)
        local what, nextTile
        if tx <= ty then
            what, nextTile = cross(r, tile, alongX, 1, vx < 0, px, py, pz, solidOnly), alongX
            -- Right through a corner: neither of the two ways round may be closed.
            if not what and ty - tx < 0.0005 then what = cross(r, tile, alongY, 2, vy < 0, px, py, pz, solidOnly) end
        else
            what, nextTile = cross(r, tile, alongY, 2, vy < 0, px, py, pz, solidOnly), alongY
            if not what and tx - ty < 0.0005 then what = cross(r, tile, alongX, 1, vx < 0, px, py, pz, solidOnly) end
        end
        if what then
            if what == "face" then px, py = r.x, r.y end
            return stop(r, what, tn, px, py, pz, tile)
        end
        tile, t = nextTile, tn
    end
    return stop(r, "gone", t, x, y, z, tile)
end

-- Distance to the first solid thing in a direction at a height, at most reach.
local probe = Path.newEnd()
function Path.free(home, x, y, z, dx, dy, reach)
    Path.trace(probe, home, x, y, z, dx * 20, dy * 20, 0, nil, true)
    if probe.what ~= "face" and probe.what ~= "back" then return reach end
    return min(reach, probe.t * 20)
end
