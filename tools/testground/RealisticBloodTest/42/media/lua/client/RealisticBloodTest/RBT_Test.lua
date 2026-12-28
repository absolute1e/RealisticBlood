-- Zombies, weapons, cleaning up, the standard test and the log.
require "RealisticBloodTest/RBT_Site"

local T = RealisticBloodTest
local floor, max, min = math.floor, math.max, math.min

T.attack = false        -- zombies stand still unless this is on
local run = nil         -- the standard test that is on: its number and the plot the player is at
local runs = 0

---------------------------------------------------------------- which way bodies fall

function T.mode()
    if RealLimbs_on then
        local fine, on = pcall(RealLimbs_on)
        if fine and on then return "RealLimbs" end
    end
    return getCore():getOptionUsePhysicsHitReaction() and "ragdoll of the game" or "no ragdoll"
end

function T.bloodVersion() return RealisticBlood and RealisticBlood.VERSION or "none" end

---------------------------------------------------------------- zombies

T.POSES = {
    { id = "stands", name = "стоят" }, { id = "lies on its back", name = "лежат на спине" }, { id = "lies on its face", name = "лежат на животе" },
    { id = "sits", name = "сидят" }, { id = "crawls", name = "ползут" },
}

local lying = {}        -- those that must not get up

local function make(x, y, z, pose, toX, toY)
    local face, back = pose == "lies on its face", pose == "lies on its back"
    -- outfit, chance of a woman, crawls, on its face, plays dead, knocked down, cannot be hurt, sits, health, recorded, height, ragdoll, burns, useless
    local list = addZombiesInOutfit(x, y, z, 1, "Generic01", 0, pose == "crawls", face, false, face or back, false, pose == "sits", 1.8,
        false, 0, false, false, not T.attack)
    local zombie = list and list:size() > 0 and list:get(0)
    if not zombie then return nil end
    zombie:setX(x + 0.5)
    zombie:setY(y + 0.5)
    local dx, dy = toX - x, toY - y
    local d = math.sqrt(dx * dx + dy * dy)
    if d > 0 then zombie:setForwardDirection(dx / d, dy / d) end
    if face or back then lying[#lying + 1] = zombie end
    return zombie
end

-- A number of zombies on a plot, always on the same tiles.
function T.spawn(p, pose, count)
    local made = 0
    local px, py = p.x + p.player[1], p.y + p.player[2]
    if count == 1 or p.id == "upstairs" then
        for i = 0, min(count, 6) - 1 do
            local step = floor((i + 1) / 2) * (i % 2 == 0 and 1 or -1)
            local x = p.id == "upstairs" and p.x + (p.zombie[1] + i) % 6 or p.x + p.zombie[1] + step
            if make(x, p.y + p.zombie[2], p.zombie[3], pose, px, py) then made = made + 1 end
        end
    else
        local top = p.open and 0 or p.zombie[2]
        local columns = count <= 5 and 5 or count <= 10 and 5 or 6
        local rows = floor((count + columns - 1) / columns)
        local across, down = floor(12 / columns), max(1, min(2, floor((12 - top) / rows)))
        for i = 0, count - 1 do
            local x = p.x + 1 + i % columns * across
            local y = p.y + top + floor((12 - top - rows * down) / 2) + floor(i / columns) * down
            if make(x, y, 0, pose, px, py) then made = made + 1 end
        end
    end
    T.log("zombies " .. made .. " of " .. count .. ", " .. pose .. ", at " .. p.id)
    if made < count and not (p.id == "upstairs" and count > 6) then T.say("Поставлено зомби: " .. made .. " из " .. count) end
    return made
end

local function each(list, act)
    for i = list:size() - 1, 0, -1 do act(list:get(i)) end
end

function T.setAttack(on)
    T.attack = on
    each(getCell():getZombieList(), function(z) z:setUseless(not on) end)
end

-- The game lets those that lie get up after a while; here they stay down until they are hit to death.
local function keepDown()
    local n = 0
    for i = 1, #lying do
        local z = lying[i]
        if z:getCurrentSquare() and not z:isDead() and not T.attack then
            if z:isOnFloor() then z:setReanimateTimer(5000) end
            n = n + 1
            lying[n] = z
        end
    end
    for i = #lying, n + 1, -1 do lying[i] = nil end
end

---------------------------------------------------------------- player

function T.go(p)
    local player = getPlayer()
    player:teleportTo(p.x + p.player[1], p.y + p.player[2], p.player[3])
    player:setX(p.x + p.player[1] + 0.5)
    player:setY(p.y + p.player[2] + 0.5)
    player:faceLocationF(p.x + p.zombie[1] + 0.5, p.y + p.zombie[2] + 0.5)
    T.here = p
end

function T.nearest()
    local player = getPlayer()
    local p = T.plotAt(player:getX(), player:getY())
    if p then return p end
    return T.here or T.plots[1]
end

function T.next()
    local at = 0
    for i, p in ipairs(T.plots) do if p == T.nearest() then at = i end end
    local p = T.plots[at % #T.plots + 1]
    T.go(p)
    T.say(p.name)
    T.log("place " .. p.id)
end

function T.setGod(on)
    T.god = on
    getPlayer():setGodMod(on)
    T.log(on and "player cannot be hurt" or "player can be hurt")
end

T.WEAPONS = {
    { id = "pistol", name = "Пистолет", item = "Base.Pistol", ammo = "Base.Bullets9mm", count = 60 },
    { id = "shotgun", name = "Дробовик", item = "Base.Shotgun", ammo = "Base.ShotgunShells", count = 48 },
    { id = "bat", name = "Бита", item = "Base.BaseballBat" },
    { id = "knife", name = "Нож", item = "Base.HuntingKnife" },
    { id = "bomb", name = "Бомбы, 5 штук", item = "Base.PipeBomb", many = 5 },
}

function T.give(w)
    local player = getPlayer()
    local bag = player:getInventory()
    local weapon = nil
    if w.many then
        for _ = 1, w.many do weapon = bag:AddItem(w.item) end
    else weapon = bag:getFirstTypeRecurse(w.item) or bag:AddItem(w.item) end
    if not weapon then return T.say("Нет предмета " .. w.item) end
    if w.ammo then
        for _ = 1, w.count do bag:AddItem(w.ammo) end
        weapon:setCurrentAmmoCount(weapon:getMaxAmmo())
        if weapon:haveChamber() then weapon:setRoundChambered(true) end
        if weapon:getMagazineType() then weapon:setContainsClip(true) end
    end
    weapon:setCondition(weapon:getConditionMax())
    player:setPrimaryHandItem(weapon)
    if weapon:isTwoHandWeapon() then player:setSecondaryHandItem(weapon) else player:setSecondaryHandItem(nil) end
    T.log("weapon " .. w.item)
end

---------------------------------------------------------------- everything clean again

-- Takes the blood of the mod away with its own functions; its code is not touched.
function T.cleanMod()
    local RB = RealisticBlood
    if not (RB and RB.Store and RB.Store.each and RB.Store.remove) then return end
    -- open wounds, bodies whose puddle is still to come, marks that wait for their frame, drops in the air
    for _, name in ipairs({ "Wounds", "Corpses", "Effects", "Drops", "Faces" }) do
        if RB[name] and RB[name].reset then RB[name].reset() end
    end
    for _, pools in ipairs({ false, true }) do
        local all = {}
        RB.Store.each(pools, function(m) all[#all + 1] = m end)
        for i = 1, #all do RB.Store.remove(all[i]) end
    end
    if RB.Pools and RB.Pools.reset then RB.Pools.reset() end
end

function T.clear()
    each(getCell():getZombieList(), function(z)
        z:removeFromWorld()
        z:removeFromSquare()
    end)
    lying = {}
    local a, bodies = T.area, 0
    for z = 0, 1 do
        for y = a.y1, a.y2 do
            for x = a.x1, a.x2 do
                local square = getCell():getGridSquare(x, y, z)
                if square then
                    local list = square:getDeadBodys()
                    if list and list:size() > 0 then each(list, function(body) square:removeCorpse(body, false) bodies = bodies + 1 end) end
                    -- takes the stains of the game off the floor one tile around
                    if square:getChunk() then square:removeBlood(false, x % 3 ~= 0 or y % 3 ~= 0) end
                end
            end
        end
    end
    local fine, err = pcall(T.cleanMod)
    if not fine then T.log("the blood of the mod could not be cleaned: " .. tostring(err)) end
    if T.lastCar then
        for _, side in ipairs({ "Front", "Rear", "Left", "Right" }) do pcall(function() T.lastCar:setBloodIntensity(side, 0) end) end
    end
    run = nil
    T.log("clean, bodies taken away: " .. bodies)
end

---------------------------------------------------------------- the standard test

-- One standing zombie on every plot, all in the same place and at the same distance each time.
function T.standard()
    T.clear()
    runs = runs + 1
    run = runs
    T.log(string.format("STANDARD TEST %d | mode %s | blood mod %s | %s", run, T.mode(), T.bloodVersion(), T.night and "night" or "day"))
    for _, p in ipairs(T.plots) do T.spawn(p, "stands", 1) end
    T.go(T.plots[1])
    T.say("Стандартный тест: " .. T.plots[1].name .. ". Дальше: клавиша End")
end

---------------------------------------------------------------- the log

local function poseOf(z)
    local how = nil
    if RealLimbs_state then
        local fine, state = pcall(RealLimbs_state, z)
        if fine and state and state ~= "none" then how = state end
    end
    local pose = z:isSitAgainstWall() and "sits" or z:isCrawling() and "crawls"
        or z:isOnFloor() and (z:isFallOnFront() and "lies on its face" or "lies on its back") or "stands"
    return how and pose .. " (RealLimbs: " .. how .. ")" or pose
end

local hits, order = {}, {}      -- what was hit in this frame

function T.onHit(attacker, target, weapon)
    if not T.active() or not instanceof(target, "IsoZombie") then return end
    local h = hits[target]
    if h then
        h.pellets = h.pellets + 1
        return
    end
    -- this comes before the damage, so it is the pose it was hit in
    local dx, dy = target:getX() - attacker:getX(), target:getY() - attacker:getY()
    hits[target] = { pellets = 1, pose = target:isDead() and "dead already" or poseOf(target), weapon = weapon and weapon:getFullType() or "nothing",
        place = T.placeName(target:getX(), target:getY()), level = floor(target:getZ()), distance = math.sqrt(dx * dx + dy * dy) }
    order[#order + 1] = target
end

local function tellHits()
    if #order == 0 then return end
    for i = 1, #order do
        local z = order[i]
        local h = hits[z]
        T.log(string.format("HIT place %s, floor %d | weapon %s | pose %s | %.1f tiles, reports %d | killed %s | mode %s | blood mod %s | %s | test %s", h.place,
            h.level, h.weapon, h.pose, h.distance, h.pellets, z:isDead() and "yes" or "no", T.mode(), T.bloodVersion(), T.night and "night" or "day",
            run and "standard " .. run or "free"))
    end
    hits, order = {}, {}
end

local timer = 0
function T.onTick()
    if not T.active() then return end
    T.buildStep()
    tellHits()
    timer = timer + 1
    if timer % 30 == 0 then keepDown() end
end

return T
