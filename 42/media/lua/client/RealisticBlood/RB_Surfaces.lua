-- What blood lands on: the floor material of a tile and the solid things standing on it.
require "RealisticBlood/RB_Core"

local RB = RealisticBlood

-- hold: blood that stays on a cell and flows no further. rough: height of the bumps.
-- pin: extra depth needed to wet the next dry cell. soak / cap: how fast and how much is absorbed.
-- drain: how fast full ground still lets blood sink away. gloss: shine of wet blood. fresh / dark: colour of absorbed blood at first and after a while.
-- look: "smooth" keeps blood on top, "soft" spreads it through fibres, "ragged" breaks it up.
local function material(m) return m end

RB.MATERIALS = {
    Ceramic  = material { hold = 0.40, rough = 0.40, pin = 0.18, soak = 0, cap = 0, gloss = 1, look = "smooth" },
    Metal    = material { hold = 0.40, rough = 0.40, pin = 0.18, soak = 0, cap = 0, gloss = 1, look = "smooth" },
    Wood     = material { hold = 0.44, rough = 0.55, pin = 0.24, soak = 0.004, cap = 0.15, gloss = 0.85, look = "smooth",
        fresh = { 0.26, 0.03, 0.02 }, dark = { 0.14, 0.03, 0.02 } },
    Concrete = material { hold = 0.46, rough = 0.95, pin = 0.34, soak = 0.012, cap = 0.25, gloss = 0.6, look = "smooth",
        fresh = { 0.27, 0.04, 0.03 }, dark = { 0.15, 0.04, 0.03 } },
    Carpet   = material { hold = 0.20, rough = 0.25, pin = 0.12, soak = 0.22, cap = 0.55, gloss = 0.12, drain = 0.008, look = "soft",
        fresh = { 0.34, 0.02, 0.02 }, dark = { 0.17, 0.02, 0.015 } },
    Grass    = material { hold = 0.16, rough = 0.90, pin = 0.22, soak = 0.20, cap = 0.75, gloss = 0.12, drain = 0.02, look = "ragged",
        fresh = { 0.26, 0.03, 0.015 }, dark = { 0.085, 0.022, 0.012 } },
    Dirt     = material { hold = 0.22, rough = 0.80, pin = 0.24, soak = 0.13, cap = 0.70, gloss = 0.25, drain = 0.014, look = "ragged",
        fresh = { 0.25, 0.03, 0.02 }, dark = { 0.10, 0.03, 0.02 } },
    Gravel   = material { hold = 0.20, rough = 1.30, pin = 0.35, soak = 0.18, cap = 0.80, gloss = 0.2, drain = 0.03, look = "ragged",
        fresh = { 0.28, 0.03, 0.02 }, dark = { 0.13, 0.03, 0.02 } },
    Sand     = material { hold = 0.14, rough = 0.60, pin = 0.18, soak = 0.30, cap = 0.90, gloss = 0.05, drain = 0.03, look = "soft",
        fresh = { 0.36, 0.05, 0.03 }, dark = { 0.18, 0.05, 0.03 } },
    Snow     = material { hold = 0.16, rough = 0.50, pin = 0.18, soak = 0.22, cap = 0.80, gloss = 0.05, drain = 0.02, look = "soft",
        fresh = { 0.62, 0.03, 0.04 }, dark = { 0.42, 0.03, 0.04 } },
}
RB.MATERIALS.BrokenGlass = RB.MATERIALS.Ceramic

local TREE = { x0 = 0.38, x1 = 0.62, y0 = 0.38, y1 = 0.62, top = 2, low = 0, closed = true, rough = true, open = true }

-- Floor material and the box of the tallest solid object of a tile. All objects are looked at, so a rug
-- on a wooden floor counts as carpet.
function RB.readSurface(tile, square)
    local name, box = nil, nil
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        local object = objects:get(i)
        local props = object:getProperties()
        if props then
            name = props:get("FootstepMaterial") or name
            local isTable = object:isTableSurface()
            local solid = props:has(IsoFlagType.solid)
            if isTable or solid or props:has(IsoFlagType.solidtrans) then
                local top = object:getSurfaceOffsetNoTable() / 96
                -- Tall furniture usually has no surface height of its own.
                if top <= 0.02 then top = solid and 0.72 or 0.36 end
                if not box or top > box.top then
                    -- Closed furniture has sides down to the floor; an open table only has an edge.
                    local closed = solid or object:getContainer() ~= nil
                    box = { x0 = 0.1, x1 = 0.9, y0 = 0.1, y1 = 0.9, top = top, low = closed and 0 or top - 0.06, closed = closed }
                end
            end
        end
    end
    if square:HasTree() then box = TREE end
    if getCell():gridSquareIsSnow(tile.x, tile.y, tile.z) then name = "Snow" end
    tile.mat = RB.MATERIALS[name] or RB.MATERIALS.Concrete
    tile.box = box
end

---------------------------------------------------------------- edges between tiles
-- What stands on the north or west side of a tile, read from the properties of the objects and not
-- from their names, so that fences and walls of other mods work as well.
-- top: height; mesh: blood flies through and runs underneath; hole: a window, "open" or "glass".

local EDGE_REFRESH = 2
local FREE = {}                       -- nothing in the way
local LOW, TALL, WALL = 0.33, 0.8, 9
local HOLE_LOW, HOLE_HIGH, HOLE_SIDE = 0.3, 0.8, 0.18
RB.HOLE_HIGH = HOLE_HIGH

local function has(text, part) return text ~= nil and string.find(text, part, 1, true) ~= nil end

-- Wire, mesh, bars and rails let blood through; boards, stone and sheet metal do not.
local function isMesh(props, wall)
    if props:has(IsoFlagType.SpearOnlyAttackThrough) then return true end
    local low = props:get("FenceTypeLow")
    if low == "Barbwire" or low == "MetalGate" or props:get("FenceTypeHigh") == "MetalGate" then return true end
    local material, kind = props:get("Material"), props:get("MaterialType")
    if material == "MetalWire" or material == "MetalBars" or material == "MetalPipe" then return true end
    local sound = props:get("ThumpSound")
    if has(sound, "Chainlink") or has(sound, "MetalPole") then return true end
    if material == "Wood" and kind ~= "Wood_Solid" then
        -- The game itself rates how well a fence hides a sneaking player: rails hide little.
        local cover = tonumber(props:get("CloseSneakBonus") or "")
        return cover ~= nil and cover <= 400
    end
    -- stair and balcony railings carry no material at all
    return not wall and not material and not low and (not kind or kind == "Fabric")
end

local function doorEdge(object, props)
    if object:IsOpen() then return nil end
    local low = props:has(IsoFlagType.HoppableN) or props:has(IsoFlagType.HoppableW)
    local mesh = has(props:get("DoorSound"), "MetalGate") or has(props:get("DoorSound"), "MetalPoleGate") or isMesh(props, true)
    return { top = low and LOW or WALL, mesh = mesh, wall = not low and not mesh }
end

local function readEdge(square, north)
    local objects = square:getObjects()
    local best, glass, barrier = nil, false, nil
    for i = 0, objects:size() - 1 do
        local object = objects:get(i)
        local props = object:getProperties()
        local edge = nil
        if not props then
            -- nothing to read
        elseif instanceof(object, "IsoWindow") then
            if object:isNorth() == north then
                glass = object:isBarricaded() or not (object:IsOpen() or object:isSmashed() or object:isDestroyed())
            end
        elseif instanceof(object, "IsoDoor") or (instanceof(object, "IsoThumpable") and object:isDoor()) then
            if object:isNorth() == north then barrier = doorEdge(object, props) or barrier end
        else
            local collide = props:has(north and IsoFlagType.collideN or IsoFlagType.collideW)
            local cut = props:has(north and IsoFlagType.cutN or IsoFlagType.cutW)
            if props:has(north and IsoFlagType.WindowN or IsoFlagType.WindowW) then
                edge = { top = WALL, wall = true, hole = "open" }
            elseif props:has(north and IsoFlagType.HoppableN or IsoFlagType.HoppableW) then
                edge = { top = LOW, mesh = isMesh(props, cut) }
            elseif props:has(north and IsoFlagType.TallHoppableN or IsoFlagType.TallHoppableW) then
                edge = { top = TALL, mesh = isMesh(props, true) }
            elseif collide and cut then
                if props:has(north and IsoFlagType.transparentN or IsoFlagType.transparentW) and isMesh(props, true) then
                    edge = { top = TALL, mesh = true }
                else
                    edge = { top = WALL, wall = true }
                end
            end
        end
        if edge and (not best or (best.mesh and not edge.mesh) or (best.mesh == edge.mesh and edge.top > best.top)) then best = edge end
    end
    if best and best.hole and glass then best.hole = "glass" end
    if glass and not best then best = { top = WALL, wall = true, hole = "glass" } end
    -- A closed door fills the gap in its wall.
    if barrier and (not best or best.mesh or best.top < barrier.top) then best = barrier end
    return best or FREE
end

local function edgeOf(tile, north)
    local field, at = north and "edgeN" or "edgeW", north and "edgeNAt" or "edgeWAt"
    if not tile[field] or RB.now - tile[at] > EDGE_REFRESH then
        tile[at] = RB.now
        tile[field] = tile.square and readEdge(tile.square, north) or FREE
    end
    return tile[field]
end

local STAIRS = { top = WALL, wall = true }

-- What stands between two tiles that share a side; nil if nothing does.
function RB.edge(a, b)
    if not a.square or not b.square then return nil end
    local edge
    if b.x < a.x then edge = edgeOf(a, false)
    elseif b.x > a.x then edge = edgeOf(b, false)
    elseif b.y < a.y then edge = edgeOf(a, true)
    else edge = edgeOf(b, true) end
    if edge == FREE then edge = nil end
    if not edge and a.square:isStairBlockedTo(b.square) then return STAIRS end
    return edge
end

-- Blood on the floor stops at walls, closed doors and solid fences, and runs under see-through ones.
function RB.blocked(a, b)
    local edge = RB.edge(a, b)
    return edge ~= nil and not edge.mesh
end

-- True if a point of a wall lies in its window. along: 0..1 on the tile side, h: height over the floor.
function RB.inHole(edge, along, h)
    return edge.hole ~= nil and h > HOLE_LOW and h < HOLE_HIGH and along > HOLE_SIDE and along < 1 - HOLE_SIDE
end

-- Moves a mark of radius r off the walls and closed furniture of its tile, so that it is neither cut
-- by them nor painted over their foot.
function RB.keepOff(tile, x, y, r)
    local fx, fy = x - tile.x, y - tile.y
    if fx < r then
        if RB.blocked(tile, RB.tile(tile.x - 1, tile.y, tile.z)) then x = tile.x + r end
    elseif fx > 1 - r and RB.blocked(tile, RB.tile(tile.x + 1, tile.y, tile.z)) then x = tile.x + 1 - r end
    if fy < r then
        if RB.blocked(tile, RB.tile(tile.x, tile.y - 1, tile.z)) then y = tile.y + r end
    elseif fy > 1 - r and RB.blocked(tile, RB.tile(tile.x, tile.y + 1, tile.z)) then y = tile.y + 1 - r end
    return x, y
end

-- Characters and vehicle on a tile, refreshed a few times a second while drops fly through it.
function RB.occupants(tile)
    if tile.peopleAt and RB.now - tile.peopleAt < 0.25 and tile.peopleAt <= RB.now then return end
    tile.peopleAt = RB.now
    tile.people, tile.vehicle = nil, nil
    local square = tile.square
    if not square then return end
    tile.vehicle = square:getVehicleContainer()
    local moving = square:getMovingObjects()
    for i = 0, moving:size() - 1 do
        local object = moving:get(i)
        if instanceof(object, "IsoPlayer") or instanceof(object, "IsoZombie") then
            tile.people = tile.people or {}
            tile.people[#tile.people + 1] = object
        end
    end
end

local lastStained = {}

-- Blood on the clothes of a character a drop flew into.
function RB.stainCharacter(chr, height)
    local last = lastStained[chr]
    if last and RB.now - last < 0.4 and last <= RB.now then return end
    lastStained[chr] = RB.now
    if chr:isAnimal() then return end
    local part = BloodBodyPartType.LowerLeg_L
    if height > 0.58 then part = BloodBodyPartType.Head
    elseif height > 0.42 then part = BloodBodyPartType.Torso_Upper
    elseif height > 0.32 then part = BloodBodyPartType.Torso_Lower
    elseif height > 0.18 then part = RB.chance(0.5) and BloodBodyPartType.UpperLeg_L or BloodBodyPartType.UpperLeg_R
    elseif RB.chance(0.5) then part = BloodBodyPartType.LowerLeg_R end
    chr:addBlood(part, false, false, false)
end

local vehicleBlood = {}
local vehicleTimer = 0

-- Blood on the side of a vehicle that a drop hit; applied in portions because each change redraws the car.
function RB.stainVehicle(vehicle, x, y, z)
    local size = vehicle:getScript():getExtents()
    local pos = vehicle:getLocalPos(x, y, z, Vector3f.new())
    local along, across = pos:z() / (size:z() / 2), pos:x() / (size:x() / 2)
    local side
    if math.abs(along) > math.abs(across) then side = along > 0 and "Front" or "Rear"
    else side = across > 0 and "Left" or "Right" end
    local sides = vehicleBlood[vehicle]
    if not sides then
        sides = {}
        vehicleBlood[vehicle] = sides
    end
    sides[side] = (sides[side] or 0) + 0.015
end

function RB.updateObjects(dt)
    vehicleTimer = vehicleTimer + dt
    if vehicleTimer < 0.5 then return end
    vehicleTimer = 0
    for vehicle, sides in pairs(vehicleBlood) do
        for side, more in pairs(sides) do
            vehicle:setBloodIntensity(side, math.min(1, vehicle:getBloodIntensity(side) + more))
        end
    end
    vehicleBlood = {}
    local keep = {}
    for chr, at in pairs(lastStained) do
        if RB.now - at < 1 then keep[chr] = at end
    end
    lastStained = keep
end

function RB.resetObjects()
    lastStained, vehicleBlood, vehicleTimer = {}, {}, 0
end
