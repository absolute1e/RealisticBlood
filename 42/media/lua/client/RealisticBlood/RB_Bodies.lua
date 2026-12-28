-- Keeps the bodies of the dead above the blood they lie in.
--
-- The game draws a falling zombie after the blood of this mod, but a body that has come to rest is a flat
-- picture (IsoDeadBody) that is drawn before it. The parts of such a picture close to the floor are no nearer
-- to the camera than the blood, so blood would cover them. The order cannot be changed from a mod, so the
-- bodies next to blood are drawn a second time, after it, by the game's own function. The depth is
-- the same both times, and that is enough to pass: a body shows again exactly where it did before, and what
-- stands in front of it (walls, furniture, other bodies) still hides it.
require "RealisticBlood/RB_Core"

local RB = RealisticBlood
local Bodies = {}
RB.Bodies = Bodies

local abs = math.abs

local REACH = 2          -- a body lying up to this many tiles away can touch a mark
local MOST_TILES = 6000  -- the memory of searched tiles is emptied when it gets larger

-- A zone is the surroundings of all blood in one drawing list, and the bodies found there. It is used again
-- and again: only what carries the present stamp counts.
function Bodies.newZone()
    return { stamp = 1, tiles = {}, marked = {}, known = 0, list = {}, n = 0 }
end

function Bodies.clear(zone)
    zone.stamp, zone.n = zone.stamp + 1, 0
    if zone.known > MOST_TILES then zone.tiles, zone.marked, zone.known = {}, {}, 0 end
end

local function keyOf(x, y, z) return ((z + 32) * 1048576 + y) * 1048576 + x end

local function add(zone, body)
    zone.n = zone.n + 1
    zone.list[zone.n] = body
end

local function search(zone, x, y, z)
    local key = keyOf(x, y, z)
    local before = zone.tiles[key]
    if before == zone.stamp then return end
    if not before then zone.known = zone.known + 1 end
    zone.tiles[key] = zone.stamp
    local square = getCell():getGridSquare(x, y, z)
    if not square then return end
    local objects = square:getStaticMovingObjects()
    for i = 0, objects:size() - 1 do
        local object = objects:get(i)
        if instanceof(object, "IsoDeadBody") then add(zone, object) end
    end
end

-- There is blood on this tile.
function Bodies.mark(zone, tile)
    local x, y, z = tile.x, tile.y, tile.z
    local key = keyOf(x, y, z)
    if zone.marked[key] == zone.stamp then return end
    zone.marked[key] = zone.stamp
    for dx = -REACH, REACH do
        for dy = -REACH, REACH do
            if abs(dx) + abs(dy) < 2 * REACH then search(zone, x + dx, y + dy, z) end
        end
    end
end

-- A body that has just come to rest must be known in the same frame, or the blood would flash over it.
function Bodies.spawned(zone, body)
    local square = body:getSquare()
    if square and zone.tiles[keyOf(square:getX(), square:getY(), square:getZ())] == zone.stamp then add(zone, body) end
end

-- level: the player's floor. The game may hide what is above it, and so nothing there is drawn again.
function Bodies.draw(zone, playerIndex, level, onScreen, px, py)
    for i = 1, zone.n do
        local body = zone.list[i]
        -- It may have been taken away since the search.
        if body:getStaticMovingObjectIndex() >= 0 then
            local x, y, square = body:getX(), body:getY(), body:getSquare()
            if square:getZ() <= level and onScreen(x, y, px, py) then
                local light = square:getLightInfo(playerIndex)
                if light then body:render(x, y, body:getZ(), light, true, false, nil) end
            end
        end
    end
end
