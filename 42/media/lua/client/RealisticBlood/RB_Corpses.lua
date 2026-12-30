-- From the death of a body to its puddle. The puddle begins when the body has come to rest, on the floor under the strongest wound,
-- where that part of the body lies now: not where it was hit, and not under the middle of the body.
-- At rest means that its bones have stopped (Body.moved), whoever moves them: an animation, the ragdoll of the game or Real Limbs. There is no
-- time after which it bleeds anyway: a body that is carried away by a car only loses drops.
-- The game makes the corpse out of the dead character when its physics (or the falling animation) is over, and the corpse keeps that pose. In
-- that moment the bones of the character can still be asked for.
require "RealisticBlood/RB_Body"
require "RealisticBlood/RB_Effects"

local RB = RealisticBlood
local Body, Drops, Pools, Shapes = RB.Body, RB.Drops, RB.Pools, RB.Shapes
local Corpses = {}
RB.Corpses = Corpses

local floor, sin, cos, atan2, sqrt, min, max, abs = math.floor, math.sin, math.cos, math.atan2, math.sqrt, math.min, math.max, math.abs

local FALL_TIME = 0.7       -- seconds a killed body takes to go down
local CHECK = 0.13          -- seconds between two looks at a body that has not stopped yet
local STILL = 0.5           -- so long it must not move to count as at rest
local SEATED = 2            -- the same for one that does not lie: it leans on something
local FAST = 0.5            -- tiles a second
local TWITCH, NOD = 0.12, 0.2 -- how far the hips and the head may move, in tiles, while it still counts as lying in the same place
local MOST_SMEARS = 5
local MOST_DROPS = 40       -- on the way

-- Distance from the middle of a corpse towards its head, for bodies whose bones cannot be asked for.
local ALONG = { head = 0.62, neck = 0.5, chest = 0.3, arm = 0.25, belly = 0.08, legs = -0.4 }

local waiting = {}          -- id -> death until the corpse appears
local falling = {}          -- the same deaths, as a list
local nextId = 1

local function say(text) if RB.debug() then print("[RB] BODY " .. text) end end

---------------------------------------------------------------- where the puddle begins

-- A body that hangs over the edge of an upper floor still lies on that floor, as long as its middle is not further out than this. The game counts it to the upper floor too.
local HANGS = 0.5
local INSIDE = 0.12         -- how far from the edge its blood comes out

-- The place on this floor that is nearest to a point in the air beside it, nil if there is none within reach.
local function edgeOf(x, y, z)
    local best, bx, by = HANGS, nil, nil
    local tx, ty = floor(x), floor(y)
    local home = RB.tile(tx, ty, z)
    for dy = -1, 1 do
        for dx = -1, 1 do
            local tile = RB.tile(tx + dx, ty + dy, z)
            if tile.solid and not tile.stairs and not RB.blocked(home, tile) then
                local px, py = max(tile.x, min(tile.x + 1, x)), max(tile.y, min(tile.y + 1, y))
                local far = sqrt((px - x) ^ 2 + (py - y) ^ 2)
                if far < best then
                    best = far
                    bx, by = max(tile.x + INSIDE, min(tile.x + 1 - INSIDE, x)), max(tile.y + INSIDE, min(tile.y + 1 - INSIDE, y))
                end
            end
        end
    end
    return bx, by
end

-- Takes the point back towards the middle of the body until it is on a floor that can be reached from there: not in the air beside an
-- edge, not behind a wall. Returns nil if there is no floor at all.
local function onFloor(x, y, z, bx, by)
    local home = RB.tile(floor(bx), floor(by), z)
    if not home.solid and not home.water then
        -- the middle of the body hangs over an edge
        local under = RB.tile(floor(x), floor(y), z)
        if under.solid or under.water then return x, y, z end
        local ex, ey = edgeOf(bx, by, z)
        if ex then return ex, ey, z end
        under = RB.groundBelow(x, y, z)
        if not under then return nil end
        return x, y, under.z
    end
    for k = 0, 4 do
        local px, py = x + (bx - x) * k / 4, y + (by - y) * k / 4
        local tile = RB.tile(floor(px), floor(py), z)
        if tile == home or tile.water and not RB.blocked(home, tile) or Shapes.reach(home, floor(px), floor(py)) then return px, py, z end
    end
    return bx, by, z
end

-- True for a body on a car, or under it: then its blood does not make a puddle on the road.
local function onVehicle(x, y, z)
    local tile = RB.tile(floor(x), floor(y), z)
    tile.peopleAt = nil
    RB.occupants(tile)
    return tile.vehicle ~= nil and tile.vehicle:isInBounds(x, y) == true
end

-- The place of a body that is not a corpse yet, on the floor under its hips.
local function placeOf(d)
    local x, y = d.seen.x or d.chr:getX(), d.seen.y or d.chr:getY()
    local z = d.seen.z and floor(d.seen.z + 0.06) or floor(d.chr:getZ() + 0.01)
    local tile = RB.tile(floor(x), floor(y), z)
    if not tile.solid and not tile.water then
        -- it hangs over the edge, or it fell down there and the game still counts it to the floor above
        local fell = d.seen.z and d.seen.z < z - 0.1
        local under = (fell or not edgeOf(x, y, z)) and RB.groundBelow(x, y, z)
        if under then z = under.z end
    end
    return x, y, z
end

-- Where the wounded part lies. Returns x, y, the middle of the body, the way it points, and where that is from.
local function woundOf(death, body)
    local chr = death.chr
    local bx, by = (body or chr):getX(), (body or chr):getY()
    if chr and (body or chr:isDead()) then
        local cx, cy = chr:getX(), chr:getY()
        Body.asked = 0
        local seen = death.seen
        -- a corpse is where the character is; before that the physics may have carried the body away from there
        if body then seen = nil end
        local p = Body.point(chr, death.part, death.hand, nil, seen and seen.x, seen and seen.y)
        if p.bone and (seen or abs(p.x - cx) < 1.5 and abs(p.y - cy) < 1.5) then
            -- the corpse may lie a little beside the character and be turned
            local turn = body and body:getAngle() - chr:getAnimAngleRadians() or 0
            local c, s = cos(turn), sin(turn)
            local function moved(x, y) return bx + c * (x - cx) - s * (y - cy), by + s * (x - cx) + c * (y - cy) end
            local x, y = moved(p.x, p.y)
            local hx, hy = moved(p.hipX, p.hipY)
            return x, y, hx, hy, p.axis + turn, "bone " .. p.bone
        end
    end
    local thing = body or chr
    local angle = body and body:getAngle() or chr:getAnimAngleRadians()
    local along = ALONG[death.part] * (thing:isFallOnFront() and 1 or -1)
    return bx + cos(angle) * along, by + sin(angle) * along, bx, by, angle, "the way it lies"
end

local lie = { x = 0, y = 0, angle = 0 }

-- size: smallest and largest scale. delay: seconds until the first blood shows.
local function bleed(death, body, delay)
    local thing = body or death.chr
    local x, y, bx, by, angle, from = woundOf(death, body)
    local z = floor(thing:getZ() + 0.01)
    if not body then
        local _
        _, _, z = placeOf(death)
    end
    x, y, z = onFloor(x, y, z, bx, by)
    if not x then return end
    lie.x, lie.y, lie.angle = bx, by, angle
    -- a cut off head or limb bleeds as fast as a cut neck; it may have come off only after the death
    if death.more and death.class ~= "severed" and Body.severed(death.chr) then death.class, death.more = "severed", min(death.more, RB.rnd(-4, -2) + RB.rnd(-1, 1)) end
    local p = Pools.start(lie, x, y, z, death.size, delay, death.more)
    if p then p.body = body end
    death.pool, death.bledAt = p, RB.now
    death.bodyX, death.bodyY = thing:getX(), thing:getY()
    say(string.format("puddle under the %s, by %s, at %.2f %.2f %d, %.1f s after death", death.part, from, x, y, z, RB.now - death.at))
    RB.Effects.note(x, y, z, "puddle: " .. death.part .. ", " .. from)
end

-- What the corpse has to know should somebody move it.
local function sign(body, death)
    local data, p = body:getModData(), death.pool
    data.RB_part = death.part
    if p then data.RB_x, data.RB_y, data.RB_z, data.RB_pool = p.x, p.y, p.z, p.serial end
end

---------------------------------------------------------------- death

-- death: part, hand, size, cause, more (seconds its puddle takes longer than others).
function Corpses.died(zombie, death)
    local data = zombie:getModData()
    data.RB_id, data.RB_part, data.RB_x, data.RB_pool = nextId, nil, nil, nil
    death.at, death.chr, death.id = RB.now, zombie, nextId
    death.x, death.y, death.smears, death.far, death.drops = zombie:getX(), zombie:getY(), 0, 0, 0
    -- seen: what Body.moved remembers. movedAt: when it moved last. wait: how long it lies still before the first blood comes out from under it
    death.seen, death.movedAt, death.nextLook, death.nextDrop, death.wait = {}, RB.now, RB.now, RB.now + 2, RB.rnd(1, 1.7)
    waiting[nextId] = death
    falling[#falling + 1], death.listed = death, true
    nextId = nextId + 1
end

local function rest(death, x, y, z)
    if death.rested then return end
    death.rested = RB.now
    say(string.format("at rest %.1f s after death, still for %.1f s, ragdoll %s, at %.2f %.2f %d", RB.now - death.at, RB.now - death.movedAt, death.ragdoll and "yes" or "no", x, y, z))
    RB.Effects.note(x, y, z, "at rest")
end

-- A body that has come to rest often twitches once more. That does not count, only if it goes somewhere else.
local function staysThere(d)
    local a, b, h, k = d.hips, d.head, d.seen[1], d.seen[2]
    if not d.rested or not a or not h then return false end
    if abs(h.x - a.x) + abs(h.y - a.y) > TWITCH or a.z and h.z and abs(a.z - h.z) > 0.1 then return false end
    return not b or not k or abs(k.x - b.x) + abs(k.y - b.y) <= NOD
end

local function keepPlace(d)
    local h, k = d.seen[1], d.seen[2]
    d.hips = h and { x = h.x, y = h.y, z = h.z }
    d.head = k and { x = k.x, y = k.y }
end

-- Follows a killed body until it lies still.
local function follow(d)
    if d.corpse then
        -- A corpse on a car: when the car drives off, or it is taken down, it bleeds where it lies then.
        if RB.now < d.nextLook then return true end
        d.nextLook = RB.now + 0.5
        local body = d.corpse
        if not body:getSquare() or RB.now - d.at > 600 then return false end
        local x, y, z = body:getX(), body:getY(), floor(body:getZ() + 0.01)
        if abs(x - d.x) + abs(y - d.y) > 0.05 then d.x, d.y, d.movedAt = x, y, RB.now end
        if RB.now - d.movedAt < d.wait or onVehicle(x, y, z) then return true end
        rest(d, x, y, z)
        bleed(d, body, 0.1)
        sign(body, d)
        return false
    end
    if not waiting[d.id] then return false end
    local chr = d.chr
    local age = RB.now - d.at
    if not chr:isDead() then return age < 1 end
    if RB.now < d.nextLook then return true end
    if d.bledAt then
        -- Only its corpse is still to come. If somebody drags it on before that, no more comes out here.
        d.nextLook = RB.now + CHECK
        local p = d.pool
        if p and not p.gone and not p.wasCut and RB.now < p.born + p.grow and Body.moved(chr, d.seen) and abs(d.seen.x - d.restX) + abs(d.seen.y - d.restY) > 0.3 then Pools.cut(p) end
        return age < 600
    end
    d.nextLook = RB.now + (age < 60 and CHECK or 1)
    if Body.isRagdoll(chr) then d.ragdoll = true end
    if Body.moved(chr, d.seen) and not staysThere(d) then d.movedAt, d.rested = RB.now, nil end
    local x, y, z = placeOf(d)
    local dx, dy = x - d.x, y - d.y
    local way, passed = sqrt(dx * dx + dy * dy), max(0.02, RB.now - (d.lookedAt or RB.now - CHECK))
    d.x, d.y, d.lookedAt = x, y, RB.now
    local still, low = RB.now - d.movedAt, Body.isLow(chr)
    -- A body that slides or rolls over the floor leaves a short smear.
    if way / passed > FAST and way < 1.5 and age > 0.25 and low and d.smears < MOST_SMEARS and d.size[2] > 0.5 then
        d.far = d.far + way
        if d.far > 0.3 then
            d.far, d.smears = 0, d.smears + 1
            Drops.smear(x, y, z, dx / way, dy / way)
        end
    end
    local carried = onVehicle(x, y, z)
    -- on a car, or dragged for long: a drop now and then
    if (carried or still < STILL) and RB.now >= d.nextDrop and d.drops < MOST_DROPS then
        d.nextDrop, d.drops = RB.now + RB.rnd(0.5, 1.2), d.drops + 1
        Drops.mark(x + RB.bell() * 0.2, y + RB.bell() * 0.2, z, RB.rnd(0.6, 0.9))
    end
    if carried or age < FALL_TIME or still < (low and STILL or SEATED) or not chr:getCurrentSquare() then return age < 600 end
    if not d.rested then keepPlace(d) end
    rest(d, x, y, z)
    -- the blood takes a moment to find its way out from under the body
    if still >= d.wait then
        d.restX, d.restY = d.seen.x or x, d.seen.y or y
        bleed(d, nil, 0.1)
    end
    return true
end

---------------------------------------------------------------- a corpse that was moved

local function moved(body, data)
    local ox, oy, oz = data.RB_x, data.RB_y, data.RB_z
    local part = ALONG[data.RB_part] and data.RB_part or "chest"
    local angle = body:getAngle()
    local along = ALONG[part] * (body:isFallOnFront() and 1 or -1)
    local bx, by, z = body:getX(), body:getY(), floor(body:getZ() + 0.01)
    local x, y
    x, y, z = onFloor(bx + cos(angle) * along, by + sin(angle) * along, z, bx, by)
    if not x or z ~= oz then return end
    local dx, dy, far = RB.normalize(x - ox, y - oy)
    if far < 0.3 then return end
    -- Whatever had not run out yet runs out here. A body never gives more than it had.
    local left = Pools.takeRest(data.RB_pool)
    if not left and not Pools.isWet(ox, oy, oz) then return end
    local home = RB.tile(floor(ox), floor(oy), oz)
    local reach = min(far, 2.4)
    for k = 1, floor(reach / 0.3) do
        local px, py = ox + dx * k * 0.3, oy + dy * k * 0.3
        if not Shapes.reach(home, floor(px), floor(py)) then break end
        Drops.smear(px, py, oz, dx, dy)
    end
    say(string.format("moved by %.1f tiles, %s", far, left and "the rest runs out here" or "nothing left"))
    data.RB_pool = nil
    if left and left > 0.02 then
        lie.x, lie.y, lie.angle = bx, by, angle
        local p = Pools.start(lie, x, y, z, { 0.72, 0.72 }, 0.8)
        if p then
            Pools.limit(p, left)
            p.body = body
            data.RB_x, data.RB_y, data.RB_z, data.RB_pool = p.x, p.y, p.z, p.serial
        end
    end
end

---------------------------------------------------------------- the corpse

function Corpses.onBody(body)
    local data = body:getModData()
    local id = data.RB_id
    data.RB_id = nil
    local death = id and waiting[id]
    if not death then
        if data.RB_x and RB.enabled() then moved(body, data) end
        return
    end
    waiting[id] = nil
    -- Some only play dead.
    if body:isFakeDead() then
        if death.pool then Pools.cut(death.pool) end
        return
    end
    if death.bledAt then
        -- it was still rolling when it began to bleed
        sign(body, death)
        if death.pool then
            death.pool.body = body
            local dx, dy = body:getX() - death.bodyX, body:getY() - death.bodyY
            if dx * dx + dy * dy > 0.09 then
                Pools.cut(death.pool)
                moved(body, data)
            end
        end
        return
    end
    local x, y, z = body:getX(), body:getY(), floor(body:getZ() + 0.01)
    death.x, death.y = x, y
    if onVehicle(x, y, z) then
        -- Real Limbs makes the corpse after a time even if a car still carries the body
        death.corpse, death.movedAt, death.nextLook = body, RB.now, RB.now + 0.5
        -- it may still be in the list
        if not death.listed then falling[#falling + 1], death.listed = death, true end
        return
    end
    rest(death, x, y, z)
    bleed(death, body, max(0.3, death.wait - (RB.now - death.movedAt)))
    sign(body, death)
end

function Corpses.update()
    local n, count = 0, #falling
    for i = 1, count do
        local d = falling[i]
        if follow(d) then
            n = n + 1
            falling[n] = d
        else
            d.listed = false
            if waiting[d.id] == d then waiting[d.id] = nil end
        end
    end
    for i = count, n + 1, -1 do falling[i] = nil end
end

function Corpses.reset() waiting, falling = {}, {} end

return Corpses
