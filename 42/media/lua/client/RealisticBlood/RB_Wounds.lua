-- What a hit does: spray along the momentum of the blow, open wounds that keep bleeding, and the
-- puddle that forms under a body depending on how it died.
require "RealisticBlood/RB_Particles"

local RB = RealisticBlood
local Wounds = {}
RB.Wounds = Wounds

local floor, sin, cos, atan2, exp, sqrt, min, max =
    math.floor, math.sin, math.cos, math.atan2, math.exp, math.sqrt, math.min, math.max

local PI = math.pi
local ZONE_HEIGHT = { head = 0.66, chest = 0.5, belly = 0.4, legs = 0.2 }
-- Distance from the middle of a lying body towards its head.
local ZONE_ALONG = { head = 0.62, chest = 0.3, belly = 0.08, legs = -0.4 }

-- flow: blood per second right after the hit. fade: seconds until it drops to about a third.
-- drip: seconds of slow dripping after the stream ends. It leaves drops on the floor, never a puddle.
local BLEED = {
    stab    = { flow = 1.3, fade = 3, drip = 20 },
    slash   = { flow = 1.5, fade = 3, drip = 20 },
    chop    = { flow = 1.7, fade = 3, drip = 20 },
    bullet  = { flow = 2.4, fade = 4, drip = 25 },
    shotgun = { flow = 3.4, fade = 4, drip = 25 },
}
local FALL_TIME = 0.7   -- seconds a killed body takes to go down
local MAX_WOUNDS_PER_BODY = 4
local MAX_WOUNDS = 60

local wounds = {}
local lastHits = {}   -- zombie -> what hit it last
local waiting = {}    -- id -> death record until the corpse appears
local pools = {}
local nextId = 1

Wounds.pools = function() return pools end
Wounds.wounds = function() return wounds end

---------------------------------------------------------------- reading a hit

local function weaponKind(attacker, weapon)
    if attacker:isDoShove() then
        return attacker:isAimAtFloor() and "stomp" or nil
    end
    if weapon:isRanged() then
        return (weapon:isRangeFalloff() or weapon:getProjectileCount() > 1) and "shotgun" or "bullet"
    end
    if weapon:isOfWeaponCategory(WeaponCategory.UNARMED) then return "blunt" end
    if weapon:isOfWeaponCategory(WeaponCategory.AXE) then return "chop" end
    if weapon:isOfWeaponCategory(WeaponCategory.SMALL_BLADE) or weapon:isOfWeaponCategory(WeaponCategory.SPEAR) then
        return "stab"
    end
    if weapon:isOfWeaponCategory(WeaponCategory.LONG_BLADE) then return "slash" end
    return "blunt"
end

local function contains(text, part) return string.find(text, part, 1, true) ~= nil end

local function hitZone(kind, target, reaction, lying)
    if lying then
        if instanceof(target, "IsoZombie") then
            if target:getHitHeadWhileOnFloor() > 0 then return "head" end
            if target:isHitLegsWhileOnFloor() then return "legs" end
        end
        return "chest"
    end
    if kind == "bullet" or kind == "shotgun" then
        local shot = target:getHitReaction() or ""
        if contains(shot, "Head") then return "head" end
        if contains(shot, "Leg") then return "legs" end
        if contains(shot, "Belly") then return "belly" end
        return "chest"
    end
    if contains(reaction, "KnifeDeath") then return "head" end
    if kind == "stab" then
        local r = RB.rnd(0, 1)
        return r < 0.25 and "head" or r < 0.7 and "chest" or "belly"
    end
    if kind == "slash" then return RB.chance(0.5) and "head" or "chest" end
    return "head"
end

-- Direction the blow drives blood in, and its upward speed range.
local function momentum(kind, reaction, fx, fy)
    if kind == "bullet" or kind == "shotgun" or kind == "stab" then return fx, fy, -0.1, 0.5 end
    local side = 0
    local forward, up0, up1 = 1, 0.2, 1.1
    if reaction == "HeadLeft" then side, forward = 0.85, 0.55
    elseif reaction == "HeadRight" then side, forward = -0.85, 0.55
    elseif reaction == "HeadTop" then up0, up1 = -0.6, 0.4
    elseif reaction == "Uppercut" then forward, up0, up1 = 0.6, 1.3, 2.4 end
    side = side * RB.SWING_SIDE
    -- (fy, -fx) points to the attacker's left on the map.
    local dx, dy = RB.normalize(fx * forward + fy * side, fy * forward - fx * side)
    return dx, dy, up0, up1
end

---------------------------------------------------------------- where a wound is

local function isLying(chr)
    if chr:isOnFloor() then return true end
    return instanceof(chr, "IsoZombie") and chr:isCrawling()
end

local function lyingPoint(x, y, angle, onFront, zone)
    local along = ZONE_ALONG[zone] * (onFront and 1 or -1)
    return x + cos(angle) * along, y + sin(angle) * along
end

local function zoneHeight(chr, zone)
    return ZONE_HEIGHT[zone] * (chr:isAnimal() and 0.6 or 1)
end

-- Point of a wound on a character. side is the wound's angle relative to where the body faces.
local function woundPoint(chr, zone, side)
    local angle = chr:getAnimAngleRadians()
    if isLying(chr) then
        local x, y = lyingPoint(chr:getX(), chr:getY(), angle, chr:isFallOnFront(), zone)
        return x, y, chr:getZ() + 0.07
    end
    local a = angle + side
    return chr:getX() + cos(a) * 0.16, chr:getY() + sin(a) * 0.16, chr:getZ() + zoneHeight(chr, zone)
end

---------------------------------------------------------------- sprays

local function count(n) return floor(n * RB.amount() + RB.rnd(0, 1)) end

local function flesh(x, y, z, dx, dy, n)
    local base = atan2(dy, dx)
    for _ = 1, count(n) do
        local a = base + RB.bell() * 1.0
        local v = RB.rnd(0.8, 3) * RB.range()
        RB.Drops.add(x, y, z, cos(a) * v, sin(a) * v, RB.rnd(0.3, 1.5), RB.rnd(0.7, 1.3), 0.15, true)
    end
end

-- Drops thrown to all sides from a point on the floor.
local function splat(x, y, z, n, speed, volume)
    for _ = 1, count(n) do
        local a = RB.rnd(-PI, PI)
        local v = RB.rnd(0.3, 1) * speed * RB.range()
        RB.Drops.add(x, y, z + 0.05, cos(a) * v, sin(a) * v, RB.rnd(0.2, 1), RB.rnd(0.6, 1.3), volume, false)
    end
end

local function spray(kind, x, y, z, fx, fy, reaction, power, lying)
    local dx, dy, up0, up1 = momentum(kind, reaction, fx, fy)
    local Drops = RB.Drops
    if lying and kind ~= "bullet" and kind ~= "shotgun" then
        if kind == "stab" then
            splat(x, y, z, 6, 1.2, 0.04)
        else
            splat(x, y, z, kind == "blunt" and 10 or 16, 1.8 * power, 0.05)
        end
        return
    end
    if kind == "blunt" then
        Drops.spray(x, y, z, dx, dy, { n = count(17 * power), spread = 0.6, v0 = 1.5 * power, v1 = 4.5 * power,
            up0 = up0, up1 = up1, size0 = 0.5, size1 = 1.1, volume = 0.03 })
    elseif kind == "slash" or kind == "chop" then
        Drops.spray(x, y, z, dx, dy, { n = count(24 * power), spread = 0.5, v0 = 1.5 * power, v1 = 5.5 * power,
            up0 = up0, up1 = up1, size0 = 0.6, size1 = 1.4, volume = 0.05 })
    elseif kind == "stab" then
        -- Little spray: most of the blood runs out of the hole. A few drops follow the blade out.
        Drops.spray(x, y, z, -dx, -dy, { n = count(5), spread = 0.7, v0 = 0.6, v1 = 1.8,
            up0 = 0, up1 = 0.8, size0 = 0.6, size1 = 1.1, volume = 0.05 })
    else
        local shot = kind == "shotgun"
        if lying then up0, up1 = 0.2, 0.9 end
        Drops.spray(x + dx * 0.15, y + dy * 0.15, z, dx, dy, { n = count(shot and 42 or 22), spread = shot and 0.65 or 0.35,
            v0 = 2, v1 = shot and 9 or 8, up0 = up0, up1 = up1 + 0.3, size0 = 0.55, size1 = 1.35, volume = 0.05 })
        -- mist hangs near the exit hole
        Drops.spray(x + dx * 0.15, y + dy * 0.15, z, dx, dy, { n = count(shot and 16 or 9), spread = 1, v0 = 0.5, v1 = 3,
            up0 = 0, up1 = 0.7, size0 = 0.35, size1 = 0.5, volume = 0 })
        -- a little comes back out of the entry hole
        Drops.spray(x - dx * 0.15, y - dy * 0.15, z, -dx, -dy, { n = count(shot and 8 or 4), spread = 0.7, v0 = 0.6, v1 = 2.2,
            up0 = 0, up1 = 0.6, size0 = 0.5, size1 = 0.9, volume = 0.03 })
        if shot then flesh(x, y, z, dx, dy, 3) end
    end
end

---------------------------------------------------------------- open wounds

local function openWound(chr, kind, zone, fx, fy, scale)
    local bleed = BLEED[kind]
    if not bleed then return end
    local onBody, oldest = 0, nil
    for i = 1, #wounds do
        if wounds[i].chr == chr then
            onBody = onBody + 1
            oldest = oldest or i
        end
    end
    if onBody >= MAX_WOUNDS_PER_BODY then table.remove(wounds, oldest)
    elseif #wounds >= MAX_WOUNDS then table.remove(wounds, 1) end
    -- Bullets leave on the far side, blades open the near side.
    local out = (kind == "bullet" or kind == "shotgun") and 1 or -1
    wounds[#wounds + 1] = {
        chr = chr, zone = zone, side = atan2(fy * out, fx * out) - chr:getAnimAngleRadians(),
        flow = bleed.flow * scale, fade = bleed.fade, drip = bleed.drip, age = 0, owed = 0,
    }
end

local DROP_VOLUME = 0.11

-- Clothes around a deadly wound are soaked through; the corpse keeps them that way.
local SOAKED = {
    head = { "Head", "Neck", "Torso_Upper" }, chest = { "Torso_Upper", "Torso_Lower", "Back" },
    belly = { "Torso_Lower", "Groin", "Back" }, legs = { "UpperLeg_L", "UpperLeg_R", "Groin" },
}

local function soakClothes(chr, zone)
    local parts = SOAKED[zone]
    for i = 1, #parts do chr:addBlood(BloodBodyPartType[parts[i]], false, true, true) end
end

local function updateWound(w, dt)
    local chr = w.chr
    w.age = w.age + dt
    -- A killed zombie object goes back to the game's stock: it "stands" again at the old place and is later
    -- used for another zombie. So a wound ends with the fall of the body, whatever the object says then.
    if not w.diedAt and chr:isDead() then w.diedAt = RB.now end
    local sink = 1
    if w.diedAt then
        sink = 1 - (RB.now - w.diedAt) / FALL_TIME
        if sink <= 0 or isLying(chr) then return false end
    end
    if w.age > w.drip or not chr:getCurrentSquare() then return false end
    local rate = w.flow * exp(-w.age / w.fade)
    -- The stream pulses while it is strong.
    local pulse = rate > 0.5 and (0.6 + 0.8 * max(0, sin(w.age * 7.5))) or 1
    w.owed = w.owed + max(rate * pulse, 0.07) * dt * RB.flowAmount()
    if w.owed < DROP_VOLUME then return true end
    local x, y, z = woundPoint(chr, w.zone, w.side)
    local a = chr:getAnimAngleRadians() + w.side
    if isLying(chr) then
        RB.Drops.mark(x + RB.bell() * 0.3, y + RB.bell() * 0.3, floor(z), RB.rnd(0.7, 1.2))
        w.owed = 0
        return true
    end
    z = chr:getZ() + (z - chr:getZ()) * sink
    RB.Drops.source = chr
    local n = min(6, floor(w.owed / DROP_VOLUME))
    w.owed = w.owed - n * DROP_VOLUME
    local push = min(1.1, rate * 0.35)
    for _ = 1, n do
        local v = push * RB.rnd(0.5, 1.1)
        local side = a + RB.bell() * 0.3
        RB.Drops.add(x, y, z + RB.rnd(-0.03, 0.01), cos(side) * v, sin(side) * v, RB.rnd(-0.3, 0.15) * push,
            RB.rnd(0.7, 1.15), DROP_VOLUME, false)
    end
    RB.Drops.source = nil
    return true
end

-- From now on the wounds of a character only bleed until its body is down.
local function closeWounds(chr)
    for i = 1, #wounds do
        if wounds[i].chr == chr then wounds[i].diedAt = RB.now end
    end
end

---------------------------------------------------------------- hits

-- True if this blow breaks the skull should it turn out to be the last one.
local function breaksSkull(kind, zone, lying, attacker, weapon)
    if zone ~= "head" then return false end
    if kind == "shotgun" then return RB.chance(0.7) end
    if kind == "stomp" then return true end
    if kind ~= "blunt" and kind ~= "chop" then return false end
    if weapon:isOfWeaponCategory(WeaponCategory.UNARMED) then return false end
    if lying then return true end
    local p = 0.2
    if attacker:isCriticalHit() then p = p + 0.4 end
    if weapon:getMaxDamage() >= 1.5 then p = p + 0.25 end
    return RB.chance(p)
end

function Wounds.onHit(attacker, target, weapon)
    if not attacker or not target or not weapon or not RB.enabled() then return end
    -- The game names a stand-in zombie as the attacker for some damage that nobody dealt by hand.
    if not instanceof(attacker, "IsoPlayer") then return end
    if target:isSkeleton() then return end
    local kind = weaponKind(attacker, weapon)
    if not kind then return end
    RB.hideVanilla(10)
    local fx, fy, distance = RB.normalize(target:getX() - attacker:getX(), target:getY() - attacker:getY())
    if distance == 0 then
        local a = attacker:getAnimAngleRadians()
        fx, fy = cos(a), sin(a)
    end
    local reaction = attacker:getVariableString("ZombieHitReaction") or ""
    local lying = isLying(target)
    local zone = hitZone(kind, target, reaction, lying)
    local power = 1
    if kind ~= "stomp" and not weapon:isRanged() then power = 0.8 + min(weapon:getMaxDamage(), 3) * 0.2 end
    if attacker:isCriticalHit() then power = power * 1.15 end

    local x, y, z = target:getX(), target:getY(), target:getZ() + zoneHeight(target, zone)
    if lying then
        x, y = lyingPoint(x, y, target:getAnimAngleRadians(), target:isFallOnFront(), zone)
        z = target:getZ() + 0.1
    end
    -- An empty-handed punch or a stomp on the body bruises more than it cuts.
    local soft = weapon:isOfWeaponCategory(WeaponCategory.UNARMED) and zone ~= "head"
    if not soft then
        RB.Drops.source = target
        spray(kind == "stomp" and "blunt" or kind, x, y, z, fx, fy, reaction, power, lying)
        RB.Drops.source = nil
        openWound(target, kind, zone, fx, fy, zone == "head" and 1.2 or 1)
        target:playBloodSplatterSound()
    end
    if instanceof(target, "IsoZombie") then
        local dx, dy = momentum(kind, reaction, fx, fy)
        local last = lastHits[target]
        lastHits[target] = {
            count = (last and RB.now - last.at < 15 and last.count or 0) + 1, at = RB.now, kind = kind, zone = zone, dx = dx, dy = dy, lying = lying,
            crushed = breaksSkull(kind, zone, lying, attacker, weapon),
        }
    end
end

---------------------------------------------------------------- deaths

-- Diameter of the puddle in tiles: smallest and largest.
local POOL_SIZE = {
    stab = { 0.42, 0.6 }, slash = { 0.5, 0.7 }, chop = { 0.52, 0.7 }, bullet = { 0.45, 0.68 }, fall = { 0.42, 0.65 },
    shotgun = { 0.75, 1 }, vehicle = { 0.7, 0.95 }, crushed = { 0.75, 1 }, heavy = { 0.7, 0.95 }, nose = { 0.2, 0.28 },
}
local HEAVY_HITS = 4       -- so many hits make any death a bloody one
local CRUSH_PATTERNS = { "burst", "fan", "rivulets", "lobes" }

local function vehicleNear(zombie)
    for i = 0, getNumActivePlayers() - 1 do
        local player = getSpecificPlayer(i)
        local vehicle = player and player:getVehicle()
        if vehicle and math.abs(vehicle:getCurrentSpeedKmHour()) > 4 then
            local dx, dy, distance = RB.normalize(zombie:getX() - vehicle:getX(), zombie:getY() - vehicle:getY())
            if distance < 7 then return dx, dy end
        end
    end
    return nil
end

-- Decides from the way it died whether a body bleeds out, how much, and in what shape.
local function judge(zombie)
    if zombie:isSkeleton() or zombie:isOnFire() then return nil end
    local hit = lastHits[zombie]
    if hit and RB.now - hit.at < 4 then
        if hit.crushed then
            return { cause = "crushed", zone = "head", size = POOL_SIZE.crushed, dx = hit.dx, dy = hit.dy, lying = hit.lying,
                pattern = CRUSH_PATTERNS[ZombRand(#CRUSH_PATTERNS) + 1] }
        end
        local size = POOL_SIZE[hit.kind]
        if size then
            if hit.count >= HEAVY_HITS then size = POOL_SIZE.heavy end
            local r = RB.rnd(0, 1)
            return { cause = hit.kind, zone = hit.zone, size = size, dx = hit.dx, dy = hit.dy, lying = hit.lying,
                pattern = r < 0.5 and "well" or r < 0.75 and "lobes" or "rivulets" }
        end
        -- Beaten to death with the skull intact: the bleeding stays inside, at most a little from the nose.
        if hit.zone == "head" and RB.chance(0.3) then
            return { cause = "blunt", zone = "head", size = POOL_SIZE.nose, dx = hit.dx, dy = hit.dy, lying = hit.lying, pattern = "well" }
        end
        return nil
    end
    local vx, vy = vehicleNear(zombie)
    if vx then
        return { cause = "vehicle", zone = RB.chance(0.5) and "head" or "chest", size = POOL_SIZE.vehicle,
            dx = vx, dy = vy, pattern = RB.chance(0.5) and "fan" or "lobes" }
    end
    if zombie:isKilledByFall() then
        return { cause = "fall", zone = "head", size = POOL_SIZE.fall, dx = 0, dy = 0, pattern = "burst" }
    end
    return nil
end

function Wounds.onDeath(zombie)
    local data = zombie:getModData()
    data.RB_id = nil
    if not RB.enabled() then return end
    local death = judge(zombie)
    lastHits[zombie] = nil
    closeWounds(zombie)
    if not death then return end
    RB.hideVanilla(12)
    if death.size ~= POOL_SIZE.nose and not zombie:isAnimal() then soakClothes(zombie, death.zone) end
    RB.Drops.source = zombie
    if death.cause == "crushed" then
        local x, y, z = zombie:getX(), zombie:getY(), zombie:getZ() + ZONE_HEIGHT.head
        if death.lying then
            x, y = lyingPoint(x, y, zombie:getAnimAngleRadians(), zombie:isFallOnFront(), "head")
            z = zombie:getZ() + 0.1
            splat(x, y, z, 26, 2.4, 0.08)
        else
            RB.Drops.spray(x, y, z, death.dx, death.dy, { n = count(30), spread = 0.8, v0 = 1, v1 = 5.5,
                up0 = 0.2, up1 = 1.6, size0 = 0.7, size1 = 1.6, volume = 0.07 })
        end
        flesh(x, y, z, death.dx, death.dy, 7)
    elseif death.cause == "vehicle" then
        RB.Drops.spray(zombie:getX(), zombie:getY(), zombie:getZ() + 0.35, death.dx, death.dy, { n = count(28),
            spread = 0.8, v0 = 1.5, v1 = 6, up0 = 0.2, up1 = 1.2, size0 = 0.6, size1 = 1.4, volume = 0.05 })
    end
    RB.Drops.source = nil
    death.at = RB.now
    data.RB_id = nextId
    waiting[nextId] = death
    nextId = nextId + 1
end

---------------------------------------------------------------- puddles under bodies

local function emitter(pool, x, y, share, angle, speed, life)
    local list = pool.emitters
    list[#list + 1] = { x = x, y = y, share = share, angle = angle, speed = speed or 0, life = life or 0, age = 0 }
end

-- Shapes. Lengths are shares of the puddle's radius, so that it stays one puddle of the size it should have.
local BUILD = {
    -- one spring under the wound
    well = function(p)
        emitter(p, p.x, p.y, 1, 0)
    end,
    -- skull burst: short rays to all sides, then a pool in the middle
    burst = function(p)
        emitter(p, p.x, p.y, 0.55, 0)
        local n = 5 + ZombRand(3)
        local start = RB.rnd(0, PI * 2)
        for i = 1, n do
            emitter(p, p.x, p.y, 0.45 / n, start + i / n * PI * 2 + RB.rnd(-0.25, 0.25), RB.rnd(0.7, 1.3) * p.radius, RB.rnd(0.6, 1))
        end
    end,
    -- blood carried on in the direction of the blow
    fan = function(p)
        local base = (p.dx ~= 0 or p.dy ~= 0) and atan2(p.dy, p.dx) or RB.rnd(-PI, PI)
        emitter(p, p.x, p.y, 0.55, 0)
        for i = -1, 1 do
            emitter(p, p.x, p.y, 0.15, base + i * 0.5 + RB.rnd(-0.1, 0.1), RB.rnd(0.5, 0.8) * p.radius, RB.rnd(1.2, 2))
        end
    end,
    -- one or two streams that wander away from the body
    rivulets = function(p)
        local n = 1 + ZombRand(2)
        local base = RB.rnd(-PI, PI)
        emitter(p, p.x, p.y, 0.7, 0)
        for i = 1, n do
            emitter(p, p.x, p.y, 0.3 / n, base + i * RB.rnd(1.2, 2.6), RB.rnd(0.35, 0.5) * p.radius, RB.rnd(3, 4.5))
        end
    end,
    -- several uneven springs that grow together
    lobes = function(p)
        local n = 2 + ZombRand(2)
        local base = RB.rnd(-PI, PI)
        emitter(p, p.x, p.y, 0.4, 0)
        for i = 1, n do
            local a = base + i / n * PI * 2 + RB.rnd(-0.5, 0.5)
            local r = RB.rnd(0.4, 0.75) * p.radius
            emitter(p, p.x + cos(a) * r, p.y + sin(a) * r, 0.6 / n, a)
        end
    end,
}

local MARGIN = 0.16   -- the picture of a puddle is this much wider than its cells

-- Starts the one puddle of a dead body. size: smallest and largest diameter.
local function startPool(body, x, y, z, death)
    local wide = RB.rnd(death.size[1], death.size[2]) * RB.poolSize() * sqrt(min(2, RB.flowAmount()))
    -- Where the floor is bloody already a new body adds little.
    local free = 1 - RB.Fluid.coverage(x, y, z, 0.5) / RB.tileLimit()
    wide = max(0.2, wide * sqrt(max(0.05, free)))
    local radius = max(0.05, (wide - MARGIN) / 2)
    local cells = PI * radius * radius * RB.Fluid.N * RB.Fluid.N
    local pool = {
        body = body, x = x, y = y, z = z, dx = death.dx, dy = death.dy, cause = death.cause, pattern = death.pattern,
        id = RB.Fluid.newId(), wide = wide, radius = radius, volume = max(1, cells) * RB.Fluid.cellVolume(x, y, z), given = 0,
        time = (death.cause == "crushed" and RB.rnd(5, 7) or RB.rnd(7, 11)) / RB.growSpeed(), age = 0, emitters = {},
    }
    BUILD[death.pattern](pool)
    pools[#pools + 1] = pool
end

function Wounds.onBody(body)
    local data = body:getModData()
    local id = data.RB_id
    if not id then return end
    data.RB_id = nil
    local death = waiting[id]
    if not death then return end
    waiting[id] = nil
    local angle = body:getAngle()
    local x, y = lyingPoint(body:getX(), body:getY(), angle, body:isFallOnFront(), death.zone)
    if death.zone ~= "head" then
        -- Out from under the body on the side the camera sees.
        local sx, sy = -sin(angle), cos(angle)
        if sx + sy < 0 then sx, sy = -sx, -sy end
        x, y = x + sx * 0.2, y + sy * 0.2
    end
    local z = floor(body:getZ() + 0.01)
    -- The head can end up behind a wall in the picture; keep the source on the body's own side of it.
    local home, tile = RB.tile(floor(body:getX()), floor(body:getY()), z), RB.tile(floor(x), floor(y), z)
    if tile ~= home and (not tile.solid or RB.blocked(home, tile)) then x, y = body:getX(), body:getY() end
    startPool(body, x, y, z, death)
end

-- A puddle grows fast at first, then slower and slower, and stops at its size.
local function updatePool(p, dt)
    if not RB.tile(floor(p.x), floor(p.y), p.z).square then return true end   -- waits while the map there is not loaded
    p.age = p.age + dt
    if p.body and p.age > 1 and p.body:getStaticMovingObjectIndex() < 0 then return false end   -- the body was taken away
    local left = 1 - min(1, p.age / p.time)
    local give = p.volume * (1 - left * left) - p.given
    if give <= 0 then return left > 0 end
    for i = 1, #p.emitters do
        local e = p.emitters[i]
        if e.life > 0 and e.age < e.life then
            e.age = e.age + dt
            e.angle = e.angle + RB.bell() * dt * 5
            local nx, ny = e.x + cos(e.angle) * e.speed * dt, e.y + sin(e.angle) * e.speed * dt
            local from, to = RB.tile(floor(e.x), floor(e.y), p.z), RB.tile(floor(nx), floor(ny), p.z)
            if from == to or (to.solid and not RB.blocked(from, to)) then e.x, e.y = nx, ny else e.age = e.life end
        end
        RB.Fluid.add(e.x, e.y, p.z, give * e.share, p.id)
    end
    p.given = p.given + give
    return left > 0
end

-- A puddle from the save that was still growing.
function Wounds.restorePool(p)
    p.emitters = {}
    emitter(p, p.x, p.y, 1, 0)
    pools[#pools + 1] = p
end

---------------------------------------------------------------- update

local tidyTimer = 0

-- Updates every entry and closes the gaps left by those that are over.
local function filter(list, update, dt)
    local n, count = 0, #list
    for i = 1, count do
        local entry = list[i]
        if update(entry, dt) then
            n = n + 1
            list[n] = entry
        end
    end
    for i = count, n + 1, -1 do list[i] = nil end
end

function Wounds.update(dt)
    filter(wounds, updateWound, dt)
    filter(pools, updatePool, dt)
    tidyTimer = tidyTimer + dt
    if tidyTimer > 10 then
        tidyTimer = 0
        local hits, deaths = {}, {}
        for zombie, hit in pairs(lastHits) do
            if RB.now - hit.at < 5 then hits[zombie] = hit end
        end
        for id, death in pairs(waiting) do
            if RB.now - death.at < 60 then deaths[id] = death end
        end
        lastHits, waiting = hits, deaths
    end
end

function Wounds.reset()
    wounds, lastHits, waiting, pools = {}, {}, {}, {}
    tidyTimer = 0
end
