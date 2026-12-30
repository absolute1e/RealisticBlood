-- What blood lands on: the floor material of a tile and the solid things standing on it.
require "RealisticBlood/RB_Core"
require "RealisticBlood/RB_Things"

local RB = RealisticBlood

-- look: "smooth" keeps blood on top with a clean edge, "soft" soaks it up through fibres, "ragged" breaks it up between
-- blades or lumps. gloss: shine of wet blood. colours: only for snow, everything else has one of the two sets of RB.colours.
-- mist: colour of the mist over ground of a strong colour, which shows through it: redder than the usual one, but as bright, so that the cloud looks no denser.
-- cover: the floor has pale joints that show through thin blood, so it is laid twice there (RB_Floor).
-- marks: how well small marks show. seams: 1 = joints between boards, 2 = joints both ways.
local RED_MIST = { 0.45, 0, 0.04 }
RB.MATERIALS = {
    Ceramic  = { look = "smooth", gloss = 1, marks = 1, seams = 2, cover = true },
    Tiles    = { look = "smooth", gloss = 0.6, marks = 0.95, cover = true },     -- tiles the game gives no material, see below
    Metal    = { look = "smooth", gloss = 1, marks = 1 },
    Wood     = { look = "smooth", gloss = 0.8, marks = 1, seams = 1, mist = RED_MIST },
    Concrete = { look = "smooth", gloss = 0.6, marks = 0.95 },
    Carpet   = { look = "soft", gloss = 0, marks = 0.85, mist = RED_MIST },
    Grass    = { look = "ragged", gloss = 0.1, marks = 0.32, mist = RED_MIST },
    Dirt     = { look = "soft", gloss = 0.1, marks = 0.6, mist = RED_MIST },
    Gravel   = { look = "ragged", gloss = 0.1, marks = 0.6 },
    Sand     = { look = "soft", gloss = 0, marks = 0.7, mist = RED_MIST },
    Snow     = { look = "soft", gloss = 0, marks = 0.9, colours = { wet = { 0.55, 0.025, 0.035 }, dry = { 0.36, 0.05, 0.05 }, drysmall = { 0.36, 0.05, 0.05 } } },
}
RB.MATERIALS.BrokenGlass = RB.MATERIALS.Ceramic

-- Rugs, carpets and door mats: objects of their own that lie on the floor. The game gives the same property to trash and broken glass.
function RB.isRug(object, props)
    if props:get("MoveType") ~= "FloorRug" then return false end
    local sprite = object:getSprite()
    local name = sprite and sprite:getName()
    return name ~= nil and not string.find(name, "trash", 1, true) and not string.find(name, "glass", 1, true)
end

-- The letters of RB_Things and what they stand for.
local digits, known = {}, {}
do
    local all = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
    for i = 1, #all do digits[string.sub(all, i, i)] = i - 1 end
end

-- The part of its tile a rug covers, by the name of its sprite: from and to in x and in y. One of another mod: all of it.
local cloths = {}
local WHOLE = { 0, 1, 0, 1 }
local function clothOf(name)
    local c = cloths[name]
    if c then return c end
    c = WHOLE
    local set, id = string.match(name, "^(.*)_(%d+)$")
    local codes = set and RB.THINGS.rugs[set]
    if codes then
        local at = tonumber(id) * 4
        local a, b, e, f = digits[string.sub(codes, at + 1, at + 1)], digits[string.sub(codes, at + 2, at + 2)], digits[string.sub(codes, at + 3, at + 3)], digits[string.sub(codes, at + 4, at + 4)]
        if a and b and e and f then c = { a / 60, b / 60, e / 60, f / 60 } end
    end
    cloths[name] = c
    return c
end

local TREE = { x0 = 0.38, x1 = 0.62, y0 = 0.38, y1 = 0.62, top = 2, low = 0, closed = true, rough = true, open = true }

-- The measured shape of a piece of furniture by the name of its sprite, nil if there is none (walls, things of other mods).

function RB.shapeOf(name)
    if not name then return nil end
    local s = known[name]
    if s == nil then
        s = false
        local set, id = string.match(name, "^(.*)_(%d+)$")
        local codes = set and RB.THINGS.sets[set]
        if codes then
            local i = tonumber(id) * 2
            local a, b = digits[string.sub(codes, i + 1, i + 1)], digits[string.sub(codes, i + 2, i + 2)]
            if a and b then s = RB.THINGS.shapes[a * 62 + b + 1] or false end
        end
        known[name] = s
    end
    return s or nil
end

-- The top of a shape: for each of the 16 rows of the tile from where to where it goes, false for none.
function RB.rowsOf(shape)
    if shape.rows then return shape.rows end
    local rows, text = {}, shape[7]
    for i = 1, 16 do
        local from = tonumber(string.sub(text, i * 2 - 1, i * 2 - 1), 16)
        rows[i] = from and { from, tonumber(string.sub(text, i * 2, i * 2), 16) } or false
    end
    shape.rows = rows
    return rows
end

-- Whether there is the top of furniture of this height at a point, on whatever tile that is.
function RB.isTop(x, y, z, top)
    local tx, ty = math.floor(x), math.floor(y)
    local b = RB.tile(tx, ty, z).box
    if not b or not b.on or math.abs(b.top - top) > 0.03 then return false end
    local row = b.rows[math.floor((y - ty) * 16) + 1]
    local i = math.floor((x - tx) * 16)
    return row ~= nil and row ~= false and i >= row[1] and i <= row[2]
end

-- Floor material and the box of the tallest solid object of a tile. All objects are looked at, so a rug-- on a wooden floor counts as carpet.
function RB.readSurface(tile, square)
    local name, box, rug = nil, nil, nil
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        local object = objects:get(i)
        local props = object:getProperties()
        if props then
            name = props:get("FootstepMaterial") or name
            -- the game forgot some floors of tiles: floors_interior_tilesandwood_01_32 to 39
            if not name and props:get("Material") == "Brick" and props:get("MoveType") == "FloorTile" then name = "Tiles" end
            -- the floor keeps its own material: only what lies on the cloth itself soaks in
            if RB.isRug(object, props) then rug = clothOf(object:getSprite():getName()) end
            local isTable = object:isTableSurface()
            local solid = props:has(IsoFlagType.solid)
            local heavy = isTable or solid or props:has(IsoFlagType.solidtrans)
            local sprite = object:getSprite()
            local shape = sprite and RB.shapeOf(sprite:getName())
            if shape then
                local top = shape[5] / 64
                if not box or top > box.top then
                    -- on: blood can lie on it (RB_Floor hangs it there). light: a chair, blood on the floor takes no notice of it.
                    local through = shape[6] == 1
                    box = { x0 = shape[1] / 16, x1 = shape[2] / 16, y0 = shape[3] / 16, y1 = shape[4] / 16, top = top, low = through and top - 0.06 or 0, rows = RB.rowsOf(shape), on = sprite:getName(),
                        closed = heavy and (solid or object:getContainer() ~= nil), light = not heavy }
                end
            elseif heavy then
                local top = object:getSurfaceOffsetNoTable() / 96
                -- Tall furniture usually has no surface height of its own.
                if top <= 0.02 then top = solid and 0.72 or 0.36 end
                if not box or top > box.top and not box.on then
                    -- Closed furniture has sides down to the floor; an open table only has an edge.
                    local closed = solid or object:getContainer() ~= nil
                    box = { x0 = 0.1, x1 = 0.9, y0 = 0.1, y1 = 0.9, top = top, low = closed and 0 or top - 0.06, closed = closed }
                end
            end
        end
    end
    if square:HasTree() then box = TREE end
    tile.snow = getCell():gridSquareIsSnow(tile.x, tile.y, tile.z)
    if tile.snow then name = "Snow" end
    tile.mat = RB.MATERIALS[name] or RB.MATERIALS.Concrete
    tile.box, tile.rug = box, rug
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

-- The same for the west side (axis 1) or the north side (axis 2) of a tile whose blood is on the screen: a door that is opened is seen at once.
function RB.edgeNow(tile, axis)
    local at = axis == 2 and "edgeNAt" or "edgeWAt"
    if tile[at] and RB.now - tile[at] > 0.25 then tile[at] = -100 end
    local edge = tile.square and edgeOf(tile, axis == 2)
    if edge == FREE then return nil end
    return edge
end

RB.HOLE_LOW, RB.HOLE_SIDE = HOLE_LOW, HOLE_SIDE
function RB.besideHole(along) return along <= HOLE_SIDE or along >= 1 - HOLE_SIDE end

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
