-- Keeps the bodies of the dead above the blood they lie in.
--
-- The game draws a falling zombie after the blood of this mod, but a body that has come to rest is a flat
-- picture (IsoDeadBody) that is drawn before it. The parts of such a picture close to the floor are no nearer
-- to the camera than the blood, so blood would cover them. The order cannot be changed from a mod, so the
-- bodies that touch blood are drawn a second time, after it, by the game's own function. The depth is
-- the same both times, and that is enough to pass: a body shows again exactly where it did before, and what
-- stands in front of it (walls, furniture, other bodies) still hides it.
require "RealisticBlood/RB_Store"
require "RealisticBlood/RB_Meter"

local RB = RealisticBlood
local Store = RB.Store
local Bodies = {}
RB.Bodies = Bodies

local abs, cos, sin, max, floor = math.abs, math.cos, math.sin, math.max, math.floor

local AGAIN = 1.2                -- seconds between two searches around the blood of a chunk
local HALF_LONG, HALF_WIDE = 0.95, 0.5   -- of a lying body, with some room for what sticks up from the floor

local searched = {}              -- squares looked at in the present search

local function touches(ca, sa, bx, by, x, y, r)
    local ex, ey = x - bx, y - by
    return abs(ex * ca + ey * sa) < HALF_LONG + r and abs(ey * ca - ex * sa) < HALF_WIDE + r
end

-- True if a body lies in or against some blood of a chunk.
local function inBlood(c, body)
    local a = body:getAngle()
    local ca, sa, bx, by = cos(a), sin(a), body:getX(), body:getY()
    for i = 1, #c.pools do
        local p = c.pools[i]
        if not p.gone and touches(ca, sa, bx, by, p.midX, p.midY, 0.6 * p.scale) then return true end
    end
    for i = 1, #c.marks do
        local m = c.marks[i]
        if not m.gone and touches(ca, sa, bx, by, m.x, m.y, m.axis and 0.35 or max(m.along, m.across)) then return true end
    end
    return false
end

local function look(c, set, tx, ty, z)
    local key = ty * 1048576 + tx
    if searched[key] then return end
    searched[key] = true
    local square = getCell():getGridSquare(tx, ty, z)
    if not square then return end
    local objects = square:getStaticMovingObjects()
    for i = 0, objects:size() - 1 do
        local object = objects:get(i)
        if instanceof(object, "IsoDeadBody") and inBlood(c, object) then set.bodies[#set.bodies + 1] = object end
    end
end

local function lookAround(c, set, x, y, reach)
    for ty = floor(y - reach), floor(y + reach) do
        for tx = floor(x - reach), floor(x + reach) do look(c, set, tx, ty, c.z) end
    end
end

local function search(c, set)
    set.bodiesAt, set.bodiesOf = RB.now, c.version
    for i = #set.bodies, 1, -1 do set.bodies[i] = nil end
    for key in pairs(searched) do searched[key] = nil end
    for i = 1, #c.pools do
        if not c.pools[i].gone then lookAround(c, set, c.pools[i].midX, c.pools[i].midY, 1.5) end
    end
    for i = 1, #c.marks do
        local m = c.marks[i]
        if not m.gone then lookAround(c, set, m.x, m.y, 1.1) end
    end
end

-- A body that has just come to rest must be known in the same frame, or the blood would flash over it.
function Bodies.spawned(body)
    local x, y, z = body:getX(), body:getY(), floor(body:getZ() + 0.01)
    for cy = floor((y - 2) / 8), floor((y + 2) / 8) do
        for cx = floor((x - 2) / 8), floor((x + 2) / 8) do
            local c = Store.chunk(cx, cy, z)
            if c and inBlood(c, body) then
                for _, set in pairs(c.views) do set.bodies[#set.bodies + 1] = body end
            end
        end
    end
end

local frame, drawn, cleared = 0, {}, 0

-- level: the player's floor. The game may hide what is above it, and so nothing there is drawn again.
function Bodies.draw(chunks, playerIndex, level, onScreen, px, py)
    frame = frame + 1
    if frame - cleared > 600 then drawn, cleared = {}, frame end
    local room = 1     -- searches in this frame at most; blood seen for the first time cannot wait
    for i = 1, #chunks do
        local c = chunks[i]
        local set = c.views[playerIndex]
        if set then
            local wait = set.bodiesOf ~= c.version and 0.25 or AGAIN
            if set.bodiesAt < 0 or (room > 0 and RB.now - set.bodiesAt > wait) then
                if set.bodiesAt >= 0 then room = room - 1 end
                search(c, set)
            end
            for k = 1, #set.bodies do
                local body = set.bodies[k]
                -- It may have been taken away since the search, or lie in the blood of two chunks.
                if drawn[body] ~= frame and body:getStaticMovingObjectIndex() >= 0 then
                    drawn[body] = frame
                    local x, y, square = body:getX(), body:getY(), body:getSquare()
                    if square:getZ() <= level and onScreen(x, y, px, py) then
                        local light = square:getLightInfo(playerIndex)
                        if light then
                            RB.Meter.bodies = RB.Meter.bodies + 1
                            body:render(x, y, body:getZ(), light, true, false, nil)
                        end
                    end
                end
            end
        end
    end
end

function Bodies.reset() frame, drawn, cleared = 0, {}, 0 end
