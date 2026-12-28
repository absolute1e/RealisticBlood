-- What a hit does: which way the blood goes, open wounds that keep bleeding, and the puddle that runs out of a
-- body depending on how it died.
require "RealisticBlood/RB_Effects"

local RB = RealisticBlood
local Wounds = {}
RB.Wounds = Wounds

local floor, sin, cos, atan2, exp, min, max =
    math.floor, math.sin, math.cos, math.atan2, math.exp, math.min, math.max

local ZONE_HEIGHT = { head = 0.66, chest = 0.5, belly = 0.4, legs = 0.2 }
-- Distance from the middle of a lying body towards its head.
local ZONE_ALONG = { head = 0.62, chest = 0.3, belly = 0.08, legs = -0.4 }

-- flow: blood per second right after the hit. fade: seconds until it drops to about a third.
-- drip: seconds of slow dripping after the stream ends. It leaves drops on the floor, never a puddle.
local BLEED = {
    stab    = { flow = 0.8, fade = 3, drip = 20 },
    slash   = { flow = 0.9, fade = 3, drip = 20 },
    chop    = { flow = 1, fade = 3, drip = 20 },
    bullet  = { flow = 1.3, fade = 4, drip = 25 },
    shotgun = { flow = 1.8, fade = 4, drip = 25 },
}
local FALL_TIME = 0.7   -- seconds a killed body takes to go down
local MAX_WOUNDS_PER_BODY = 4
local MAX_WOUNDS = 60

local wounds = {}
local lastHits = {}   -- zombie -> what hit it last
local waiting = {}    -- id -> death record until the corpse appears
local blasts = {}     -- explosions of the last moments
local nextId = 1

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
-- The fifth value is the side a swing goes to.
local function momentum(kind, reaction, fx, fy)
    if kind == "bullet" or kind == "shotgun" or kind == "stab" then return fx, fy, -0.1, 0.45, 1 end
    local side = 0
    local forward, up0, up1 = 1, 0.1, 0.8
    if reaction == "HeadLeft" then side, forward = 0.85, 0.55
    elseif reaction == "HeadRight" then side, forward = -0.85, 0.55
    elseif reaction == "HeadTop" then up0, up1 = -0.6, 0.4
    elseif reaction == "Uppercut" then forward, up0, up1 = 0.6, 0.6, 1.1 end
    side = side * RB.SWING_SIDE
    -- (fy, -fx) points to the attacker's left on the map.
    local dx, dy = RB.normalize(fx * forward + fy * side, fy * forward - fx * side)
    return dx, dy, up0, up1, side < 0 and -1 or 1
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

-- Where a part of the body really is, not where it would be if the character stood upright: a running zombie leans far forward.
-- The game does not give the place of a bone away, but it answers whether one is nearer to a character than some distance.
-- Asked a few times about the character itself, that tells how far the part is from the spot between its feet. The numbers are those
-- of the skeleton of people and zombies (SkeletonBone); animals have others.
local BONE = { head = 6, chest = 4, belly = 3, legs = 21 }
local FARTHEST = 1.7
local canAsk = true

local function ask(chr, other, bone, distance) return chr:DoSwingCollisionBoneCheck(other, bone, distance) end

local function offset(chr, zone)
    if not canAsk or chr:isAnimal() or not chr:hasAnimationPlayer() then return nil end
    local ok, inside = pcall(ask, chr, chr, BONE[zone], FARTHEST)
    if not ok then
        canAsk = false      -- another version of the game: go by the pose alone
        return nil
    end
    if not inside then return nil end
    local low, high = 0, FARTHEST
    for _ = 1, 7 do
        local middle = (low + high) / 2
        if ask(chr, chr, BONE[zone], middle) then high = middle else low = middle end
    end
    return (low + high) / 2
end

-- The point of a wound. from: who dealt it, to find out whether the body leans forward or back; may be nil.
local function bodyPoint(chr, zone, from)
    local x, y, z = chr:getX(), chr:getY(), chr:getZ()
    local lying = isLying(chr)
    local angle = chr:getAnimAngleRadians()
    local height = ZONE_HEIGHT[zone] * (chr:isAnimal() and 0.6 or 1)
    local d = offset(chr, zone)
    if not d then
        if lying then
            x, y = lyingPoint(x, y, angle, chr:isFallOnFront(), zone)
            return x, y, z + 0.1
        end
        return x, y, z + height
    end
    local way = 1
    if lying and not chr:isFallOnFront() then way = -1 end
    local fx, fy = cos(angle) * d, sin(angle) * d
    if from and from ~= chr and d > 0.12 then
        -- of the two places in question, ahead and behind, the one that is as far from the other as the bone is
        local ax, ay = from:getX() - x, from:getY() - y
        local ahead = math.sqrt((ax - fx) * (ax - fx) + (ay - fy) * (ay - fy))
        local behind = math.sqrt((ax + fx) * (ax + fx) + (ay + fy) * (ay + fy))
        if math.abs(ahead - behind) > 0.1 then
            local near = ask(from, chr, BONE[zone], (ahead + behind) / 2)
            if near == (ahead < behind) then way = 1 else way = -1 end
        end
    end
    if lying then return x + fx * way, y + fy * way, z + 0.1 end
    -- The further out it is, the lower: the body is tilted and the knees are bent.
    local tilt = min(1, d / (height * 2.45))
    return x + fx * way, y + fy * way, z + max(0.08, height * (1 - 1.5 * tilt * tilt))
end
Wounds.bodyPoint = bodyPoint

-- Point of an open wound, on the side of the body it was made. side: its angle relative to where the body faces.
local function woundPoint(chr, zone, side)
    local x, y, z = bodyPoint(chr, zone, nil)
    if isLying(chr) then return x, y, z end
    local a = chr:getAnimAngleRadians() + side
    return x + cos(a) * 0.14, y + sin(a) * 0.14, z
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

local DROP_VOLUME = 0.17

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
        RB.Drops.mark(x + RB.bell() * 0.3, y + RB.bell() * 0.3, floor(z), RB.rnd(0.6, 1))
        w.owed = 0
        return true
    end
    z = chr:getZ() + (z - chr:getZ()) * sink
    RB.Drops.source = chr
    local n = min(4, floor(w.owed / DROP_VOLUME))
    w.owed = w.owed - n * DROP_VOLUME
    local push = min(0.5, rate * 0.3)
    for _ = 1, n do
        local v = push * RB.rnd(0.5, 1.1)
        local side = a + RB.bell() * 0.3
        RB.Drops.add(x, y, z + RB.rnd(-0.03, 0.01), cos(side) * v, sin(side) * v, RB.rnd(-0.3, 0.15) * push,
            RB.rnd(0.65, 1.1), DROP_VOLUME, "drip")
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

-- The game reports every pellet of a shotgun as a hit of its own. All reports on one target in one frame are one hit:
-- they are collected here and answered together before the frame is over.
local pending, waitingHits = {}, 0

local function sameBlow(target)
    for i = 1, waitingHits do
        if pending[i].target == target then return pending[i] end
    end
    return nil
end

local function answer(h, share)
    local target, kind, zone = h.target, h.kind, h.zone
    local x, y, z = bodyPoint(target, zone, h.attacker)
    local tile = RB.tile(floor(target:getX()), floor(target:getY()), floor(target:getZ() + 0.01))
    local dx, dy, up0, up1, side = momentum(kind, h.reaction, h.fx, h.fy)
    if h.lying then up0, up1 = 0.1, 0.7 end
    -- how much of a shotgun's load hit: a few pellets from afar, most of them from close by
    h.near = 0
    if kind == "shotgun" then
        local all = max(2, h.pellets)
        h.near = max(0, min(1, 0.7 * min(1, (h.count - 1) / (all * 0.6)) + 0.3 * (1.25 - h.distance / 7)))
    end
    h.side, h.tile, h.chr, h.share = side, tile, target, share
    RB.Drops.source = target
    RB.Effects.hit(kind == "stomp" and "blunt" or kind, x, y, z, dx, dy, up0, up1, h)
    RB.Drops.source = nil
    openWound(target, kind, zone, h.fx, h.fy, zone == "head" and 1.2 or 1)
    target:playBloodSplatterSound()
end

function Wounds.answerHits()
    if waitingHits == 0 then return end
    local n = waitingHits
    waitingHits = 0
    local meter = RB.Meter
    local started, before = nil, nil
    if meter.on then started, before = getTimestampMs(), meter.particlesMade() end
    local share = n == 1 and 1 or max(0.4, 1.4 / n)
    for i = 1, n do
        answer(pending[i], share)
        pending[i].target, pending[i].chr, pending[i].attacker = nil, nil, nil
    end
    if started then
        local pellets = 0
        for i = 1, n do pellets = pellets + pending[i].count end
        meter.hit(pending[1].weapon or "?", pending[1].distance, n, pellets, started, before)
    end
end

function Wounds.onHit(attacker, target, weapon)
    if not attacker or not target or not weapon or not RB.enabled() then return end
    -- The game names a stand-in zombie as the attacker for some damage that nobody dealt by hand.
    if not instanceof(attacker, "IsoPlayer") then return end
    if target:isSkeleton() then return end
    local h = sameBlow(target)
    if h then
        h.count = h.count + 1
        if h.zone ~= "head" and hitZone(h.kind, target, h.reaction, h.lying) == "head" then h.zone = "head" end
        return
    end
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
    -- An empty-handed punch or a stomp on the body bruises more than it cuts.
    if not (weapon:isOfWeaponCategory(WeaponCategory.UNARMED) and zone ~= "head") then
        waitingHits = waitingHits + 1
        h = pending[waitingHits]
        if not h then
            h = {}
            pending[waitingHits] = h
        end
        h.target, h.kind, h.zone, h.reaction, h.lying, h.power = target, kind, zone, reaction, lying, power
        h.attacker = attacker
        h.fx, h.fy, h.distance, h.count, h.pellets = fx, fy, distance, 1, weapon:getProjectileCount()
        h.weapon = RB.Meter.on and weapon:getFullType() or nil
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

-- Scale of the puddle: smallest and largest. 1 is about a tile long and 0.4 wide.
local POOL_SIZE = {
    stab = { 0.72, 0.88 }, slash = { 0.76, 0.92 }, chop = { 0.78, 0.94 }, bullet = { 0.74, 0.92 }, fall = { 0.7, 0.92 },
    shotgun = { 0.9, 1.03 }, vehicle = { 0.88, 1.03 }, crushed = { 0.9, 1.03 }, heavy = { 0.88, 1.03 }, blast = { 0.9, 1.03 }, nose = { 0.34, 0.44 },
}
local HEAVY_HITS = 4       -- so many hits make any death a bloody one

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

-- An explosion that killed it: the way from there.
local function blastNear(zombie)
    for i = #blasts, 1, -1 do
        local b = blasts[i]
        if RB.now - b.at < 0.6 and b.z == floor(zombie:getZ() + 0.01) then
            local dx, dy, distance = RB.normalize(zombie:getX() - b.x, zombie:getY() - b.y)
            if distance < b.range + 1 then
                if distance == 0 then dx = 1 end
                return dx, dy
            end
        end
    end
    return nil
end

function Wounds.onExplosion(trap, square)
    if not trap or not square or not RB.enabled() then return end
    local range = trap:getExplosionRange()
    if range <= 0 then return end
    if #blasts > 8 then table.remove(blasts, 1) end
    blasts[#blasts + 1] = { x = square:getX() + 0.5, y = square:getY() + 0.5, z = square:getZ(), range = range, at = RB.now }
    RB.hideVanilla(6)
end

-- Decides from the way it died whether a body bleeds out and how much.
local function judge(zombie)
    if zombie:isSkeleton() then return nil end
    local bx, by = blastNear(zombie)
    if bx then return { cause = "blast", zone = "chest", size = POOL_SIZE.blast, dx = bx, dy = by } end
    if zombie:isOnFire() then return nil end
    local hit = lastHits[zombie]
    if hit and RB.now - hit.at < 4 then
        if hit.crushed then
            return { cause = "crushed", zone = "head", size = POOL_SIZE.crushed, dx = hit.dx, dy = hit.dy, lying = hit.lying }
        end
        local size = POOL_SIZE[hit.kind]
        if size then
            if hit.count >= HEAVY_HITS then size = POOL_SIZE.heavy end
            return { cause = hit.kind, zone = hit.zone, size = size }
        end
        -- Beaten to death with the skull intact: the bleeding stays inside, at most a little from the nose.
        if hit.zone == "head" and RB.chance(0.3) then
            return { cause = "blunt", zone = "head", size = POOL_SIZE.nose }
        end
        return nil
    end
    local vx, vy = vehicleNear(zombie)
    if vx then
        return { cause = "vehicle", zone = RB.chance(0.5) and "head" or "chest", size = POOL_SIZE.vehicle,
            dx = vx, dy = vy }
    end
    if zombie:isKilledByFall() then
        return { cause = "fall", zone = "head", size = POOL_SIZE.fall }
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
    -- The blow that killed it is answered first.
    Wounds.answerHits()
    RB.Drops.source = zombie
    local tile = RB.tile(floor(zombie:getX()), floor(zombie:getY()), floor(zombie:getZ() + 0.01))
    if death.cause == "crushed" then
        local x, y, z = bodyPoint(zombie, "head", nil)
        RB.Effects.crush(tile, x, y, z, death.dx, death.dy, death.lying)
    elseif death.cause == "vehicle" then
        RB.Effects.run(tile, zombie:getX(), zombie:getY(), zombie:getZ() + 0.35, death.dx, death.dy)
    elseif death.cause == "blast" then
        RB.Effects.hit("blast", zombie:getX(), zombie:getY(), zombie:getZ() + 0.4, death.dx, death.dy, 0, 0.8, { zone = "chest", power = 1, tile = tile, chr = zombie })
    end
    RB.Drops.source = nil
    death.at = RB.now
    data.RB_id = nextId
    waiting[nextId] = death
    nextId = nextId + 1
end

---------------------------------------------------------------- puddles under bodies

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
        x, y = x + sx * 0.14, y + sy * 0.14
    end
    local z = floor(body:getZ() + 0.01)
    -- The head can end up behind a wall in the picture; keep the source on the body's own side of it.
    local home, tile = RB.tile(floor(body:getX()), floor(body:getY()), z), RB.tile(floor(x), floor(y), z)
    if tile ~= home and (not tile.solid or RB.blocked(home, tile)) then x, y = body:getX(), body:getY() end
    -- The body has just come to rest; the blood takes a moment to find its way out.
    RB.Pools.start(body, x, y, z, death.size, RB.rnd(1, 2))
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
    wounds, lastHits, waiting, blasts = {}, {}, {}, {}
    waitingHits = 0
    tidyTimer = 0
end
