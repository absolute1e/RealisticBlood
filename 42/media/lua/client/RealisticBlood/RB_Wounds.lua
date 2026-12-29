-- What a hit does: which way the blood goes, open wounds that keep bleeding, and the puddle that runs out of a
-- body depending on how it died.
require "RealisticBlood/RB_Effects"
require "RealisticBlood/RB_Corpses"

local RB = RealisticBlood
local Body, Corpses = RB.Body, RB.Corpses
local Wounds = {}
RB.Wounds = Wounds

local floor, sin, cos, atan2, exp, min, max =
    math.floor, math.sin, math.cos, math.atan2, math.exp, math.min, math.max

-- flow: blood per second right after the hit. fade: seconds until it drops to about a third.
-- drip: seconds of slow dripping after the stream ends. It leaves drops on the floor, never a puddle.
local BLEED = {
    stab    = { flow = 0.8, fade = 3, drip = 20 },
    slash   = { flow = 0.9, fade = 3, drip = 20 },
    chop    = { flow = 1, fade = 3, drip = 20 },
    bullet  = { flow = 1.3, fade = 4, drip = 25 },
    shotgun = { flow = 1.8, fade = 4, drip = 25 },
    blunt   = { flow = 0.5, fade = 2, drip = 4 },       -- a few drops by the feet
}
-- Something blunt breaks the skin little by little: how much blood the first blow to a place gives, the second and so on, and the last one to the head.
local BLOWS, LAST_BLOW = { 0.4, 0.6, 0.75, 0.85 }, 1.35
local FALL_TIME = 0.7   -- seconds a killed body takes to go down
local MAX_WOUNDS_PER_BODY = 4
local MAX_WOUNDS = 60
local MOST_STAINS = 4    -- under a wound of a body that lies on the floor and lives

local wounds = {}
local lastHits = {}   -- zombie -> what hit it last
local blasts = {}     -- explosions of the last moments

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

-- For everything but the place of the wound a hit belongs to one of four zones.
local ZONE = { head = "head", neck = "head", chest = "chest", arm = "chest", belly = "belly", legs = "legs" }

-- The part of the body that was hit, and its side ("L", "R" or nil). "aim": the game does not say, it is what the attacker aims at.
local function hitPart(kind, target, reaction, lying)
    if kind == "bullet" or kind == "shotgun" then
        local shot = target:getHitReaction() or ""
        local last = string.sub(shot, -1)
        local side = (last == "L" or last == "R") and last or nil
        if contains(shot, "Head") then return "head" end
        if contains(shot, "Leg") then return "legs", side end
        if contains(shot, "Belly") then return "belly" end
        if contains(shot, "Shoulder") then return "arm", side end
        if contains(shot, "Chest") then return "chest" end
        return "aim"
    end
    if lying then
        if instanceof(target, "IsoZombie") then
            if target:getHitHeadWhileOnFloor() > 0 then return "head" end
            if target:isHitLegsWhileOnFloor() then return "legs" end
        end
        return "chest"
    end
    if contains(reaction, "KnifeDeath") then return "head" end
    if kind == "stab" then
        local r = RB.rnd(0, 1)
        return r < 0.25 and "head" or r < 0.7 and "chest" or "belly"
    end
    if kind == "slash" then return RB.chance(0.5) and (RB.chance(0.4) and "neck" or "head") or "chest" end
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

local isLying = Body.isLow

-- An open wound stays on the body: its place is kept as seen from the body. The bones are asked again only when the body goes down or gets up.
local function fasten(w, p, out)
    local chr = w.chr
    local a = chr:getAnimAngleRadians()
    local x, y = p.x, p.y
    if not p.low then x, y = Body.onItsSide(chr, x + cos(a + w.side) * out, y + sin(a + w.side) * out, p.z) end
    local dx, dy = x - chr:getX(), y - chr:getY()
    w.ahead, w.aside, w.up, w.low = dx * cos(a) + dy * sin(a), dy * cos(a) - dx * sin(a), p.z - chr:getZ(), isLying(chr)
end

local function woundPoint(w)
    local chr = w.chr
    if isLying(chr) ~= w.low then fasten(w, Body.point(chr, w.part, w.hand, nil), 0.14) end
    local a = chr:getAnimAngleRadians()
    local c, s = cos(a), sin(a)
    return chr:getX() + c * w.ahead - s * w.aside, chr:getY() + s * w.ahead + c * w.aside, chr:getZ() + w.up
end

---------------------------------------------------------------- open wounds

local function openWound(chr, kind, h, scale)
    local bleed = BLEED[kind]
    if not bleed then return end
    if kind == "blunt" then
        -- the next blow opens the same wound further
        for i = 1, #wounds do
            local w = wounds[i]
            if w.chr == chr and w.blunt and w.part == h.at.part and not w.diedAt then
                w.flow, w.age = bleed.flow * scale, 0
                return
            end
        end
    end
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
    local w = {
        chr = chr, part = h.at.part, hand = h.hand, side = atan2(h.fy * out, h.fx * out) - chr:getAnimAngleRadians(),
        flow = bleed.flow * scale, fade = bleed.fade, drip = bleed.drip, age = 0, owed = 0, blunt = kind == "blunt",
    }
    fasten(w, h.at, 0.14)
    wounds[#wounds + 1] = w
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
    -- while the body goes down it sprinkles once more
    if w.blunt and w.diedAt then rate = max(rate, 0.6) end
    -- The stream pulses while it is strong.
    local pulse = rate > 0.5 and (0.6 + 0.8 * max(0, sin(w.age * 7.5))) or 1
    w.owed = w.owed + max(rate * pulse, 0.07) * dt * RB.flowAmount()
    if w.owed < DROP_VOLUME then return true end
    local x, y, z = woundPoint(w)
    local a = chr:getAnimAngleRadians() + w.side
    if isLying(chr) then
        -- One that is alive only gets a small stain under the wound; a puddle belongs to the dead.
        w.owed, w.stains = 0, (w.stains or 0) + 1
        if w.stains <= MOST_STAINS then
            x, y = Body.onItsSide(chr, x + RB.bell() * 0.12, y + RB.bell() * 0.12, z)
            if w.blunt then RB.Drops.dab(x, y, floor(z)) else RB.Drops.mark(x, y, floor(z), RB.rnd(0.6, 1)) end
        end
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
        if w.blunt then
            -- here and there, not one after the other on a line
            side, v = a + RB.bell() * 2.2, RB.rnd(0.05, 0.75)
            if RB.Path.free(RB.tile(floor(x), floor(y), floor(chr:getZ() + 0.01)), x, y, z, cos(side), sin(side), 0.5) < 0.5 then v = 0.03 end
        end
        local p = RB.Drops.add(x, y, z + RB.rnd(-0.03, 0.01), cos(side) * v, sin(side) * v, RB.rnd(-0.3, 0.15) * push,
            RB.rnd(0.65, 1.1), DROP_VOLUME, "drip")
        if p and w.blunt then p.dab = "few" end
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

---------------------------------------------------------------- how fast a body bleeds out

-- Seconds until the puddle is whole, by what opened the wound: the fastest and the slowest one.
local TIME = {
    blast = { 15, 30 }, blastFar = { 40, 70 }, neck = { 20, 35 }, shotgun = { 30, 50 }, rifle = { 30, 50 }, chop = { 35, 55 }, slash = { 35, 55 }, bullet = { 50, 80 }, stab = { 60, 90 },
    crushed = { 60, 90 }, vehicle = { 60, 120 }, fall = { 60, 100 }, blunt = { 100, 150 }, stomp = { 100, 150 }, other = { 60, 90 },
}
local TORN = 0.4           -- of its range: so close to an explosion a body is torn apart

-- What kind of wound a blow makes, for the time.
local function timeOf(kind, part, weapon)
    if (kind == "slash" or kind == "chop") and part == "neck" then return "neck" end
    -- rifles need both hands
    if kind == "bullet" and weapon:isRequiresEquippedBothHands() then return "rifle" end
    if kind == "blunt" and not (weapon:isOfWeaponCategory(WeaponCategory.BLUNT) or weapon:isOfWeaponCategory(WeaponCategory.SMALL_BLUNT) or weapon:isOfWeaponCategory(WeaponCategory.UNARMED)) then return "other" end
    return kind
end

-- The heavier of two wounds: the one that bleeds out sooner.
local function heavier(a, b)
    if not a or not b then return a or b end
    return TIME[b][1] + TIME[b][2] < TIME[a][1] + TIME[a][2] and b or a
end

-- Each body has its own time. Head and neck bleed faster, arms and legs slower.
local function pickTime(class, part)
    local from, to = 0.15, 0.85
    if part == "head" or part == "neck" then from, to = 0, 0.6 elseif part == "arm" or part == "legs" then from, to = 0.4, 1 end
    local t = TIME[class]
    return t[1] + (t[2] - t[1]) * RB.rnd(from, to)
end

---------------------------------------------------------------- hits

-- How much a wound bleeds, compared with others.
local RANK = { shotgun = 5, chop = 4, bullet = 4, slash = 3, stab = 2, stomp = 1, blunt = 1 }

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

local AT = { "x", "y", "z", "part", "pose", "bone", "why", "ragdoll", "low" }

-- Finds the place of the wound in the moment of the hit.
local function locate(h)
    local p = Body.point(h.target, h.part, h.hand, h.attacker)
    h.at = h.at or {}
    for i = 1, #AT do h.at[AT[i]] = p[AT[i]] end
    h.part, h.zone = p.part, ZONE[p.part]
    if RB.debug() then
        print(string.format("[RB] WOUND %s: %s%s | body %s | ragdoll %s | %.2f levels above the floor | %s", h.kind, p.part, h.hand and " " .. h.hand or "", p.pose,
            p.ragdoll and "yes" or "no", p.z - h.target:getZ(), p.bone and "bone " .. p.bone or "by the pose, " .. (p.why or "?")) .. " | bones" .. Body.lengths())
    end
end

local function nearness(h, count)
    return max(0, min(1, 0.7 * min(1, (count - 1) / (max(2, h.pellets) * 0.6)) + 0.3 * (1.25 - h.distance / 7)))
end

local function answer(h, share)
    local target, kind, zone, at = h.target, h.kind, h.zone, h.at
    local x, y, z = at.x, at.y, at.z
    local tile = RB.tile(floor(target:getX()), floor(target:getY()), floor(target:getZ() + 0.01))
    local dx, dy, up0, up1, side = momentum(kind, h.reaction, h.fx, h.fy)
    -- Shot or struck from above: at the floor the blood goes along it.
    if at.low then up0, up1 = 0, 0.22 end
    -- how much of a shotgun's load hit: a few pellets from afar, most of them from close by
    h.near, h.near1, h.near2 = 0, nil, nil
    if kind == "shotgun" then
        h.near = nearness(h, h.count)
        -- The pellets up to the deadly one and those after it: such a shot gives the blood of both parts, but in one burst.
        if h.first and h.count > h.first then h.near1, h.near2 = nearness(h, h.first), nearness(h, h.count - h.first) end
    end
    h.side, h.tile, h.chr, h.share = side, tile, target, share
    h.much = nil
    if kind == "blunt" then h.much = BLOWS[min(#BLOWS, h.before + 1)] * (h.last and zone == "head" and LAST_BLOW or 1) end
    RB.Drops.source = target
    RB.Effects.hit(kind == "stomp" and "blunt" or kind, x, y, z, dx, dy, up0, up1, h)
    RB.Drops.source = nil
    openWound(target, kind, h, (zone == "head" and 1.2 or 1) * (h.near1 and 2 or 1) * (h.much or 1))
    target:playBloodSplatterSound()
end

function Wounds.answerHits()
    Body.asked = 0
    if waitingHits == 0 then return end
    local n = waitingHits
    waitingHits = 0
    local meter = RB.Meter
    local started, before = nil, nil
    if meter.on then started, before = getTimestampMs(), meter.particlesMade() end
    local share = n == 1 and 1 or max(0.4, 1.4 / n)
    for i = 1, n do
        answer(pending[i], share)
        pending[i].target, pending[i].chr, pending[i].attacker, pending[i].death = nil, nil, nil, nil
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
        if h.zone ~= "head" and hitPart(h.kind, target, h.reaction, h.lying) == "head" then
            h.part, h.hand = "head", nil
            locate(h)
            -- the puddle comes from the same wound
            if h.death then h.death.part, h.death.hand = h.part, nil end
        end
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
    local part, hand = hitPart(kind, target, reaction, lying)
    local zone = ZONE[part] or "chest"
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
        h.target, h.kind, h.part, h.hand, h.reaction, h.lying, h.power = target, kind, part, hand, reaction, lying, power
        h.attacker, h.first, h.death, h.last, h.before = attacker, nil, nil, false, 0
        h.fx, h.fy, h.distance, h.count, h.pellets = fx, fy, distance, 1, weapon:getProjectileCount()
        h.weapon = RB.Meter.on and weapon:getFullType() or nil
        locate(h)
        zone = h.zone
    end
    if instanceof(target, "IsoZombie") then
        local dx, dy = momentum(kind, reaction, fx, fy)
        local last = lastHits[target]
        if last and RB.now - last.at >= 15 then last = nil end
        -- blows with something blunt to the same part before this one
        local struck = kind == "blunt" and last and last.struckAt == (h and h.part) and last.struck or 0
        if h then h.before = struck end
        -- of several wounds the strongest one is where the puddle comes from
        local rank = (RANK[kind] or 1) + (zone == "head" and 0.5 or 0)
        local worst = last and last.worst
        if not worst or rank >= worst.rank then worst = { rank = rank, kind = kind, part = h and h.part or zone, hand = h and h.hand } end
        lastHits[target] = {
            worst = worst, count = (last and last.count or 0) + 1, at = RB.now, kind = kind, zone = zone, dx = dx, dy = dy, lying = lying,
            struck = kind == "blunt" and struck + 1 or 0, struckAt = h and h.part,
            crushed = breaksSkull(kind, zone, lying, attacker, weapon), time = heavier(last and last.time, timeOf(kind, h and h.part or zone, weapon)),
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

-- An explosion that killed it: the way from there, and whether it was close to the middle.
local function blastNear(zombie)
    for i = #blasts, 1, -1 do
        local b = blasts[i]
        if RB.now - b.at < 0.6 and b.z == floor(zombie:getZ() + 0.01) then
            local dx, dy, distance = RB.normalize(zombie:getX() - b.x, zombie:getY() - b.y)
            if distance < b.range + 1 then
                if distance == 0 then dx = 1 end
                return dx, dy, distance < b.range * TORN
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
    local bx, by, torn = blastNear(zombie)
    if bx then return { cause = "blast", zone = "chest", size = POOL_SIZE.blast, dx = bx, dy = by, time = torn and "blast" or "blastFar" } end
    if zombie:isOnFire() then return nil end
    local hit = lastHits[zombie]
    if hit and RB.now - hit.at < 4 then
        if hit.crushed then
            return { cause = "crushed", zone = "head", size = POOL_SIZE.crushed, dx = hit.dx, dy = hit.dy, lying = hit.lying,
                blunt = hit.kind == "blunt" or hit.kind == "stomp", time = hit.kind == "blunt" and heavier(hit.time, "crushed") or hit.time }
        end
        local size = POOL_SIZE[hit.kind]
        if size then
            if hit.count >= HEAVY_HITS then size = POOL_SIZE.heavy end
            return { cause = hit.kind, zone = hit.zone, size = size, time = hit.time }
        end
        -- Beaten to death, but it bled from an earlier wound already.
        if hit.worst and POOL_SIZE[hit.worst.kind] then return { cause = hit.worst.kind, zone = hit.zone, size = POOL_SIZE[hit.worst.kind], time = hit.time } end
        -- Beaten to death with the skull intact: the bleeding stays inside, at most a little from the nose.
        if hit.zone == "head" and RB.chance(0.3) then
            return { cause = "blunt", zone = "head", size = POOL_SIZE.nose, time = hit.time }
        end
        return nil
    end
    local vx, vy = vehicleNear(zombie)
    if vx then
        return { cause = "vehicle", zone = RB.chance(0.5) and "head" or "chest", size = POOL_SIZE.vehicle,
            dx = vx, dy = vy, time = "vehicle" }
    end
    if zombie:isKilledByFall() then
        return { cause = "fall", zone = "head", size = POOL_SIZE.fall, time = "fall" }
    end
    return nil
end

function Wounds.onDeath(zombie)
    local data = zombie:getModData()
    data.RB_id = nil
    if not RB.enabled() then return end
    -- The game also calls it a death when one begins to play dead, and when a corpse that was carried is put down.
    if zombie.isFakeDead and zombie:isFakeDead() or zombie.isReanimatedForGrappleOnly and zombie:isReanimatedForGrappleOnly() then return end
    local last = lastHits[zombie]
    local worst = last and last.worst
    local death = judge(zombie)
    lastHits[zombie] = nil
    closeWounds(zombie)
    if not death then return end
    RB.hideVanilla(12)
    if death.size ~= POOL_SIZE.nose and not zombie:isAnimal() then soakClothes(zombie, death.zone) end
    -- The blow that killed it is not answered yet: the game reports the other pellets of the same shot only after the death, and all of them
    -- are one hit. They are answered together with the next tick.
    local blow = sameBlow(zombie)
    if blow then blow.first, blow.last = blow.count, true end
    RB.Drops.source = zombie
    local tile = RB.tile(floor(zombie:getX()), floor(zombie:getY()), floor(zombie:getZ() + 0.01))
    if death.cause == "crushed" then
        local p = Body.point(zombie, "head", nil, nil)
        RB.Effects.crush(tile, p.x, p.y, p.z, death.dx, death.dy, p.low, death.blunt)
    elseif death.cause == "vehicle" then
        RB.Effects.run(tile, zombie:getX(), zombie:getY(), zombie:getZ() + 0.35, death.dx, death.dy)
    elseif death.cause == "blast" then
        local p = Body.point(zombie, "chest", nil, nil)
        RB.Effects.hit("blast", p.x, p.y, p.z, death.dx, death.dy, 0, 0.8, { zone = "chest", power = 1, tile = tile, chr = zombie })
    end
    RB.Drops.source = nil
    -- A broken skull bleeds more than anything else.
    if death.cause == "crushed" or not worst or death.cause == "blast" or death.cause == "vehicle" then death.part = death.zone
    else
        death.part, death.hand = worst.part, worst.hand
        if blow then blow.death = death end
    end
    -- wounds of the last seconds count, whatever it died of in the end
    death.class = heavier(death.time, last and RB.now - last.at < 4 and last.time) or "other"
    death.time = pickTime(death.class, death.part)
    Corpses.died(zombie, death)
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
    Corpses.update(dt)
    RB.Pools.update()
    tidyTimer = tidyTimer + dt
    if tidyTimer > 10 then
        tidyTimer = 0
        local hits = {}
        for zombie, hit in pairs(lastHits) do
            if RB.now - hit.at < 15 then hits[zombie] = hit end
        end
        lastHits = hits
    end
end

function Wounds.reset()
    wounds, lastHits, blasts = {}, {}, {}
    Corpses.reset()
    waitingHits = 0
    tidyTimer = 0
    Body.reset()
end
