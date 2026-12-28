-- From the death of a body to its puddle. The puddle begins when the body has come to rest, on the floor under the strongest wound,
-- where that part of the body lies now: not where it was hit, and not under the middle of the body.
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
local STILL = 0.4           -- so long it must not move to count as at rest
local LONGEST = 3           -- after that it bleeds where it is
local SLOW, FAST = 0.12, 0.5 -- tiles a second
local MOST_SMEARS = 5

-- Distance from the middle of a corpse towards its head, for bodies whose bones cannot be asked for.
local ALONG = { head = 0.62, neck = 0.5, chest = 0.3, arm = 0.25, belly = 0.08, legs = -0.4 }

local waiting = {}          -- id -> death until the corpse appears
local falling = {}          -- the same deaths, as a list
local nextId = 1

local function say(text) if RB.debug() then print("[RB] BODY " .. text) end end

---------------------------------------------------------------- where the puddle begins

-- Takes the point back towards the middle of the body until it is on a floor that can be reached from there: not in the air beside an
-- edge, not behind a wall. Returns nil if there is no floor at all.
local function onFloor(x, y, z, bx, by)
    local home = RB.tile(floor(bx), floor(by), z)
    if not home.solid and not home.water then
        -- the middle of the body hangs over an edge
        local under = RB.tile(floor(x), floor(y), z)
        if under.solid or under.water then return x, y, z end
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

-- Where the wounded part lies. Returns x, y, the middle of the body, the way it points, and where that is from.
local function woundOf(death, body)
    local chr = death.chr
    local bx, by = (body or chr):getX(), (body or chr):getY()
    if chr and (body or chr:isDead()) then
        local cx, cy = chr:getX(), chr:getY()
        Body.asked = 0
        local p = Body.point(chr, death.part, death.hand, nil)
        if p.bone and abs(p.x - cx) < 1.5 and abs(p.y - cy) < 1.5 then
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
    x, y, z = onFloor(x, y, z, bx, by)
    if not x then return end
    lie.x, lie.y, lie.angle = bx, by, angle
    local p = Pools.start(lie, x, y, z, death.size, delay)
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

-- death: part, hand, size, cause.
function Corpses.died(zombie, death)
    local data = zombie:getModData()
    data.RB_id, data.RB_part, data.RB_x, data.RB_pool = nextId, nil, nil, nil
    death.at, death.chr, death.id = RB.now, zombie, nextId
    death.x, death.y, death.still, death.smears, death.far = zombie:getX(), zombie:getY(), 0, 0, 0
    waiting[nextId] = death
    falling[#falling + 1] = death
    nextId = nextId + 1
end

local function rest(death)
    if death.rested then return end
    death.rested = RB.now
    say(string.format("at rest %.1f s after death, ragdoll %s", RB.now - death.at, death.ragdoll and "yes" or "no"))
    RB.Effects.note(death.x, death.y, floor(death.chr:getZ() + 0.01), "at rest")
end

-- Follows a killed body until it lies still. Only its place is looked at, no bones.
local function follow(d, dt)
    if not waiting[d.id] then return false end
    local chr = d.chr
    if not chr:isDead() then return RB.now - d.at < 1 end
    local x, y = chr:getX(), chr:getY()
    local dx, dy = x - d.x, y - d.y
    local way = sqrt(dx * dx + dy * dy)
    d.x, d.y = x, y
    local speed, age = way / dt, RB.now - d.at
    if Body.isRagdoll(chr) then d.ragdoll = true end
    if speed < SLOW then d.still = d.still + dt else d.still = 0 end
    if not d.rested and age > FALL_TIME and d.still >= STILL and Body.isLow(chr) then rest(d) end
    -- A body that slides or rolls over the floor leaves a short smear.
    if speed > FAST and way < 1 and age > 0.25 and Body.isLow(chr) and d.smears < MOST_SMEARS and d.size[2] > 0.5 then
        d.far = d.far + way
        if d.far > 0.3 then
            d.far, d.smears = 0, d.smears + 1
            Drops.smear(x, y, floor(chr:getZ() + 0.01), dx / way, dy / way)
        end
    end
    if age > LONGEST and not d.bledAt and chr:getCurrentSquare() and (Body.isLow(chr) or age > 2 * LONGEST) then
        rest(d)
        bleed(d, nil, 0.3)
    end
    return age < 60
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
    death.x, death.y = body:getX(), body:getY()
    rest(death)
    -- The blood takes a moment to find its way out from under the body.
    bleed(death, body, max(0.4, RB.rnd(1, 2) - (RB.now - death.rested)))
    sign(body, death)
end

function Corpses.update(dt)
    local n, count = 0, #falling
    for i = 1, count do
        local d = falling[i]
        if follow(d, dt) then
            n = n + 1
            falling[n] = d
        else
            waiting[d.id] = nil
        end
    end
    for i = count, n + 1, -1 do falling[i] = nil end
end

function Corpses.reset() waiting, falling = {}, {} end

return Corpses
