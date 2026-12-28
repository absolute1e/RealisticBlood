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
    { id = "stands", text = "stands" }, { id = "lies on its back", text = "back" }, { id = "lies on its face", text = "face" },
    { id = "sits", text = "sits" }, { id = "crawls", text = "crawls" },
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

-- The tiles for a number of zombies on a plot: always the same ones.
local function tilesFor(p, count)
    local tiles = {}
    if count == 1 or p.id == "upstairs" then
        for i = 0, min(count, 6) - 1 do
            local step = floor((i + 1) / 2) * (i % 2 == 0 and 1 or -1)
            local x = p.id == "upstairs" and p.x + (p.zombie[1] + i) % 6 or p.x + p.zombie[1] + step
            tiles[#tiles + 1] = { x, p.y + p.zombie[2], p.zombie[3] }
        end
        return tiles
    end
    local top = p.open and 0 or p.zombie[2]
    local columns = count <= 10 and 5 or 6
    local rows = floor((count + columns - 1) / columns)
    local across, down = floor(12 / columns), max(1, min(2, floor((12 - top) / rows)))
    for i = 0, count - 1 do
        tiles[#tiles + 1] = { p.x + 1 + i % columns * across, p.y + top + floor((12 - top - rows * down) / 2) + floor(i / columns) * down, 0 }
    end
    return tiles
end

-- Zombies are ordered here and made while the game runs: not in a pause, not on tiles that are not loaded. What fails is tried again, and after
-- two seconds each is looked for once more.
local TRIES, AGAIN, CHECK = 10, 700, 2000     -- times, milliseconds between them, milliseconds until the last look
local orders = {}

function T.waiting() return #orders end

function T.spawn(p, pose, count)
    orders[#orders + 1] = { plot = p, pose = pose, tiles = tilesFor(p, count), made = {}, tries = 0, wait = 0, lost = 0 }      -- wait: until when
end

local function there(z)
    if z:isDead() then return "dead" end       -- shot already, that is what they are for
    return z:getCurrentSquare() and "there" or nil
end

local function giveUp(o, made, why)
    T.log("zombies " .. made .. " of " .. #o.tiles .. ", " .. o.pose .. ", at " .. o.plot.id .. ", GIVEN UP after " .. o.tries .. " tries: " .. why)
    -- one word is enough when a whole test fails
    if T.toldWhy ~= why then T.say("ZombiesFailed", tostring(made), tostring(#o.tiles), T.text("Why_" .. why)) end
    T.toldWhy = why
end

-- Returns true while there is something left to do.
local function work(o)
    if o.checkAt then
        if getTimestampMs() < o.checkAt then return true end
        local count, dead, gone = 0, 0, 0
        for i = 1, #o.tiles do
            local state = there(o.made[i])
            if state == "dead" then dead = dead + 1 elseif state then count = count + 1 else
                gone = gone + 1
                o.made[i] = nil
            end
        end
        T.log("check after 2 s at " .. o.plot.id .. ": there " .. count .. ", dead already " .. dead .. ", gone " .. gone .. " of " .. #o.tiles)
        if gone == 0 then return false end
        o.lost = o.lost + 1
        if o.lost > 2 then
            giveUp(o, count + dead, "gone")
            return false
        end
        o.checkAt, o.tries, o.wait = nil, 0, getTimestampMs() + AGAIN
        return true
    end
    if getTimestampMs() < o.wait then return true end
    local p, px, py = o.plot, o.plot.x + o.plot.player[1], o.plot.y + o.plot.player[2]
    local made, why, now = 0, nil, 0
    for i, t in ipairs(o.tiles) do
        if not o.made[i] and now < 6 then
            now = now + 1
            if not getCell():getGridSquare(t[1], t[2], t[3]) then why = "map"
            elseif not T.allowZombies() then why = "setting"
            else
                o.made[i] = make(t[1], t[2], t[3], o.pose, px, py)
                if not o.made[i] then why = why or "game" end
            end
        end
        if o.made[i] then made = made + 1 end
    end
    if made == #o.tiles then
        T.log("zombies " .. made .. " of " .. #o.tiles .. ", " .. o.pose .. ", at " .. p.id .. (o.tries > 0 and ", after " .. o.tries + 1 .. " tries" or ""))
        T.toldWhy = nil
        o.checkAt = getTimestampMs() + CHECK
        return true
    end
    if not why then return true end       -- a large group comes a few at a time
    o.tries = o.tries + 1
    if o.tries >= TRIES then
        giveUp(o, made, why)
        return false
    end
    o.wait = getTimestampMs() + AGAIN
    return true
end

local function placeZombies()
    if #orders == 0 or isGamePaused() then return end
    local n = 0
    for i = 1, #orders do
        local o = orders[i]
        if work(o) then
            n = n + 1
            orders[n] = o
        end
    end
    for i = #orders, n + 1, -1 do orders[i] = nil end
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
    local p = T.after(T.nearest())
    T.go(p)
    T.log("place " .. p.id)
end

-- The plot that comes after this one.
function T.after(p)
    for i, q in ipairs(T.plots) do if q == p then return T.plots[i % #T.plots + 1] end end
    return T.plots[1]
end

function T.keyOf(name) return getKeyName(getCore():getKey(name)) end

-- What floor this is, what weapon is in the hands, and which plot is next.
function T.hintText()
    local p = T.nearest()
    local weapon = getPlayer():getPrimaryHandItem()
    return T.text("Hint", T.nameOf(p), weapon and weapon:getDisplayName() or T.text("NoWeapon"), T.nameOf(T.after(p)), T.keyOf("RBTest_Next"))
end

function T.setGod(on)
    T.god = on
    getPlayer():setGodMod(on)
    T.log(on and "player cannot be hurt" or "player can be hurt")
end

T.WEAPONS = {
    { id = "pistol", item = "Base.Pistol", ammo = "Base.Bullets9mm", count = 60 },
    { id = "shotgun", item = "Base.Shotgun", ammo = "Base.ShotgunShells", count = 48 },
    { id = "bat", item = "Base.BaseballBat" },
    { id = "knife", item = "Base.HuntingKnife" },
    { id = "bomb", item = "Base.PipeBomb", many = 5 },
}

function T.give(w)
    local player = getPlayer()
    local bag = player:getInventory()
    local weapon = nil
    if w.many then
        for _ = 1, w.many do weapon = bag:AddItem(w.item) end
    else weapon = bag:getFirstTypeRecurse(w.item) or bag:AddItem(w.item) end
    if not weapon then return T.say("NoItem", w.item) end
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
    lying, orders = {}, {}
    T.toldWhy = nil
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
    T.stopSeries()
    T.clear()
    runs = runs + 1
    run = runs
    T.log(string.format("STANDARD TEST %d | mode %s | blood mod %s | %s", run, T.mode(), T.bloodVersion(), T.night and "night" or "day"))
    for _, p in ipairs(T.plots) do T.spawn(p, "stands", 1) end
    T.go(T.plots[1])
end

---------------------------------------------------------------- the series: many shots from one place

-- weapon: number in T.WEAPONS. The ground changes the weapon and places the next zombie by itself; the player only shoots.
T.SERIES = { { weapon = 2, count = 10 }, { weapon = 1, count = 5 }, { weapon = 3, count = 5 } }
local SERIES_PLOT, SERIES_WAIT = "light-tiles", 4000      -- milliseconds to look at what a shot left
local series = nil

local function seriesZombie()
    T.clear()
    local p, step = series.plot, T.SERIES[series.step]
    T.give(T.WEAPONS[step.weapon])
    T.go(p)
    -- for a blow one has to stand close
    if not T.WEAPONS[step.weapon].ammo then getPlayer():setX(p.x + p.zombie[1] + 1.6) end
    T.spawn(p, "stands", 1)
    series.nextAt = nil
end

function T.startSeries()
    series = { step = 1, done = 0 }
    for _, p in ipairs(T.plots) do if p.id == SERIES_PLOT then series.plot = p end end
    T.log(string.format("SERIES begins | mode %s | blood mod %s", T.mode(), T.bloodVersion()))
    seriesZombie()
end

function T.stopSeries() series = nil end

function T.seriesText()
    if not series then return nil end
    return T.text("Series_" .. T.WEAPONS[T.SERIES[series.step].weapon].id, tostring(series.done), tostring(T.SERIES[series.step].count))
end

local function seriesHit(weapon, dead)
    if not series or series.nextAt then return end
    local step = T.SERIES[series.step]
    if weapon ~= T.WEAPONS[step.weapon].item then return end
    series.done = series.done + 1
    T.log("SERIES " .. T.WEAPONS[step.weapon].id .. " " .. series.done .. " of " .. step.count)
    if dead or series.done >= step.count then series.nextAt = getTimestampMs() + SERIES_WAIT end
end

local function seriesStep()
    if not series or not series.nextAt or isGamePaused() or getTimestampMs() < series.nextAt then return end
    if series.done >= T.SERIES[series.step].count then
        if not T.SERIES[series.step + 1] then
            series = nil
            T.log("SERIES done")
            T.say("SeriesDone")
            return
        end
        series.step, series.done = series.step + 1, 0
    end
    seriesZombie()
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
        seriesHit(h.weapon, z:isDead())
    end
    hits, order = {}, {}
end

local timer = 0
function T.onTick()
    if not T.active() then return end
    T.buildStep()
    tellHits()
    placeZombies()
    seriesStep()
    timer = timer + 1
    if timer % 30 == 0 then keepDown() end
end

return T
