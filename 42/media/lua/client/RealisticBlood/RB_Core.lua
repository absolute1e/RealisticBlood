-- Realistic Blood: shared state, settings and small helpers.
require "PZAPI/ModOptions"

RealisticBlood = RealisticBlood or {}
local RB = RealisticBlood

RB.VERSION = "3.1.1"
RB.now = 0            -- seconds of unpaused play time since the world was loaded
RB.raining = false

-- Which side a right-handed swing throws blood to: 1 = to the attacker's left, -1 = to the right.
RB.SWING_SIDE = 1

local floor, sin, sqrt, min, max = math.floor, math.sin, math.sqrt, math.min, math.max

function RB.rnd(a, b) return ZombRandFloat(a, b) end
function RB.chance(p) return ZombRandFloat(0, 1) < p end

-- Bell-shaped random number in -1..1.
function RB.bell() return (ZombRandFloat(-1, 1) + ZombRandFloat(-1, 1) + ZombRandFloat(-1, 1)) / 3 end

function RB.normalize(x, y)
    local l = sqrt(x * x + y * y)
    if l < 0.0001 then return 0, 0, 0 end
    return x / l, y / l, l
end

-- Repeatable 0..1 noise for a pair of integers.
function RB.hash(x, y)
    local n = sin(x * 12.9898 + y * 78.233) * 43758.5453
    return n - floor(n)
end

-- Smooth 0..1 noise.
function RB.noise(x, y)
    local ix, iy = floor(x), floor(y)
    local fx, fy = x - ix, y - iy
    fx = fx * fx * (3 - 2 * fx)
    fy = fy * fy * (3 - 2 * fy)
    local a, b = RB.hash(ix, iy), RB.hash(ix + 1, iy)
    local c, d = RB.hash(ix, iy + 1), RB.hash(ix + 1, iy + 1)
    return (a + (b - a) * fx) * (1 - fy) + (c + (d - c) * fx) * fy
end

---------------------------------------------------------------- settings

-- hit: particles of one hit on one target. active: particles on the screen. threads: strings of one hit. blood: how many
-- marks a hit leaves. All of it is about new blood only: what lies there already is never touched by the setting.
-- onTile, onFace: small marks on one tile or one side of it; what comes on top melts into them.
local QUALITY = {
    { hit = 24, active = 140, threads = 8,  blood = 0.6,  onTile = 8,  onFace = 6 },
    { hit = 46, active = 300, threads = 15, blood = 1,    onTile = 12, onFace = 10 },
    { hit = 70, active = 520, threads = 20, blood = 1.25, onTile = 16, onFace = 14 },
}
-- Marks and puddles on the whole map. Over that the oldest and smallest go, but only where nobody sees it.
RB.MOST_MARKS, RB.MOST_POOLS = 5000, 700

local options = PZAPI.ModOptions:create("RealisticBlood", getText("UI_RB_Title"))
local function slider(id, name, from, to, step, value)
    return options:addSlider(id, getText("UI_RB_" .. name), from, to, step, value, getText("UI_RB_" .. name .. "_tip"))
end
local function tick(id, name, value)
    return options:addTickBox(id, getText("UI_RB_" .. name), value, getText("UI_RB_" .. name .. "_tip"))
end
local optEnabled = tick("enabled", "Enabled", true)
local optTotal = slider("total", "Total", 0.2, 2, 0.1, 1.0)
local optForce = slider("range", "Force", 0.3, 2, 0.1, 1.0)
local optMist = slider("mist", "Mist", 0, 2, 0.1, 1.0)
local optThreads = slider("threads", "Threads", 0, 2, 0.1, 1.0)
local optAmount = slider("amount", "Amount", 0.2, 2.5, 0.1, 1.0)
local optFlow = slider("flow", "Flow", 0.2, 2.5, 0.1, 1.0)
local optPool = slider("poolSize", "Pool", 0.3, 2, 0.1, 1.0)
local optTile = slider("tileLimit", "Tile", 0.2, 1, 0.05, 0.5)
local optGrow = slider("growSpeed", "Grow", 0.5, 3, 0.1, 1.0)
local optDry = slider("dryTime", "Dry", 0.2, 10, 0.2, 1.0)
local optFade = slider("fadeTime", "Fade", 0.2, 10, 0.2, 1.0)
local optKeep = tick("keepSmall", "Keep", false)
local optVanilla = tick("hideVanilla", "HideVanilla", true)
local optWalls = tick("walls", "Walls", true)
local optWallAmount = slider("wallAmount", "WallAmount", 0, 2, 0.1, 1.0)
local optQuality = options:addComboBox("quality", getText("UI_RB_Quality"), getText("UI_RB_Quality_tip"))
optQuality:addItem("UI_RB_Quality_Low", false)
optQuality:addItem("UI_RB_Quality_Medium", true)
optQuality:addItem("UI_RB_Quality_High", false)
local optGuard = tick("fpsGuard", "Guard", true)
local optDebug = tick("debug", "Debug", false)

function RB.limits() return QUALITY[optQuality:getValue()] or QUALITY[2] end
local QUALITY_NAMES = { "low", "medium", "high" }
function RB.qualityName() return QUALITY_NAMES[optQuality:getValue()] or "?" end
function RB.debug() return optDebug:getValue() == true end

-- How much of the mist and of the drops in the air is shown: 1, or less while the frame rate is down. Marks are not touched.
RB.load = 1
local LOW_FPS, GOOD_FPS = 50, 60
local guardTimer, slowFor, sinceStart = 0, 0, 0

function RB.guard(seconds)
    sinceStart, guardTimer = sinceStart + seconds, guardTimer + seconds
    if guardTimer < 0.5 then return end
    local passed = guardTimer
    guardTimer = 0
    if not optGuard:getValue() or sinceStart < 10 then
        RB.load, slowFor = 1, 0
        return
    end
    local fps = getAverageFPS()
    if fps < LOW_FPS then
        slowFor = slowFor + passed
        if slowFor >= 2 then RB.load = max(0.4, RB.load - 0.2) end
    else
        slowFor = 0
        if fps > GOOD_FPS then RB.load = min(1, RB.load + 0.2) end
    end
end

local QUALITY_NAMES = { "low", "medium", "high" }
function RB.qualityName() return QUALITY_NAMES[optQuality:getValue()] or "?" end
function RB.debug() return optDebug:getValue() == true end

function RB.wallsEnabled() return optWalls:getValue() and optWallAmount:getValue() > 0 end
function RB.wallAmount() return optWallAmount:getValue() end
function RB.poolSize() return optPool:getValue() end
function RB.tileLimit() return optTile:getValue() end   -- share of a tile that puddles may cover
function RB.growSpeed() return optGrow:getValue() end
function RB.force() return optForce:getValue() end
function RB.mist() return optMist:getValue() end
function RB.threads() return optThreads:getValue() end

---------------------------------------------------------------- the life of a mark
-- Blood appears, dries and vanishes by erosion: a threshold runs over a mask with noise and eats the
-- shape, instead of the whole mark turning paler. The masks are cut into frames beforehand, 0 = whole and
-- 15 = nothing left, and two neighbouring frames are blended.
--
-- A mark has: born (may lie a little ahead: the blood is still flying), appear (seconds it spreads for),
-- dry (seconds until it is dry), and small ones also wait and fade (seconds they stay dry and vanish in).
-- RB.now runs with the game: faster on fast forward, not at all on pause.

RB.LAST = 15
local WET_FOR = 0.1   -- first part of the drying time in which nothing can be seen yet

local stage = { fresh = nil, dry = 0, eaten = 0 }

-- fresh: frame of the wet layer or nil. dry: strength of the dry layer under it. eaten: its frame.
-- Returns nil while there is nothing to see and false when the mark is gone for good. The table is reused.
function RB.stage(m)
    local age = RB.now - m.born
    if age < 0 then return nil end
    stage.eaten, stage.dry = 0, 0
    if age < m.appear then
        local left = 1 - age / m.appear
        stage.fresh = RB.LAST * left * left
        return stage
    end
    local dry = m.dry * optDry:getValue()
    local p = (age - m.appear) / dry
    if p < 1 then
        p = (p - WET_FOR) / (1 - WET_FOR)
        stage.fresh = p > 0 and RB.LAST * p or 0
        stage.dry = max(0, min(1, p * 12))
        return stage
    end
    stage.fresh, stage.dry = nil, 1
    -- kept: a run came out of it, and it stays as long as that (RB_Faces)
    if m.fade and not m.kept and not optKeep:getValue() then
        local q = (age - m.appear - dry - m.wait) / (m.fade * optFade:getValue())
        if q >= 1 then return false end
        stage.eaten = q > 0 and RB.LAST * q or 0
    end
    return stage
end

-- Gives a mark the times of a small drop or of a large trace.
function RB.setTimes(m, small)
    m.born = m.born or RB.now
    m.appear = m.appear or RB.rnd(0.08, 0.2)
    if small then
        m.dry, m.wait, m.fade = RB.rnd(40, 90), RB.rnd(0, 60), RB.rnd(60, 180)
    else
        m.dry = RB.rnd(120, 240)
    end
    m.wash, m.dryAt = 0, RB.rain
    return m
end

function RB.isDry(m) return RB.now >= m.born + m.appear + m.dry * optDry:getValue() end

function RB.keepsSmall() return optKeep:getValue() == true end
function RB.fadeSpeed() return optFade:getValue() end

-- Seconds until a small mark begins to vanish.
function RB.fadesIn(m) return m.born + m.appear + m.dry * optDry:getValue() + m.wait - RB.now end

function RB.drySpeed() return optDry:getValue() end

---------------------------------------------------------------- vanilla blood
-- The game throws its own blood while the sandbox option "BloodLevel" is above 1. There is no switch
-- for a single effect, so the option is lowered only during a fight and put back right after it.
-- It is also put back whenever the game is paused or saved from Lua. The player's own value is kept
-- in the save's mod data meanwhile, so it survives even a crash or a closed window mid-fight.

-- One splash on walls does not ask for the option: a blow that wounds but does not kill (IsoGameCharacter.hitConsequences) looks at a property of the weapon instead. That one is
-- taken away together with the option and given back with it. It is not written into saves. What was on the map before is never touched.

local vanillaLevel = nil
local hideFor = 0
local weapons = {}         -- those whose property was taken away

local function bloodOption() return getSandboxOptions():getOptionByName("BloodLevel") end
local function saved() return ModData.getOrCreate("RealisticBlood") end

local function lowerVanilla()
    if vanillaLevel then return end
    local option = bloodOption()
    local level = option:getValue()
    if level > 1 then
        vanillaLevel = level
        saved().bloodLevel = level
        option:setValue(1)
    end
end

-- To be called before the game deals with a blow.
function RB.quietWeapon(weapon)
    if not weapon or not RB.enabled() or not optVanilla:getValue() or not instanceof(weapon, "HandWeapon") or not weapon:isSplatBloodOnNoDeath() then return end
    weapon:setSplatBloodOnNoDeath(false)
    weapons[#weapons + 1] = weapon
end

function RB.restoreVanilla()
    for i = #weapons, 1, -1 do
        weapons[i]:setSplatBloodOnNoDeath(true)
        weapons[i] = nil
    end
    if not vanillaLevel then return end
    bloodOption():setValue(vanillaLevel)
    vanillaLevel = nil
    saved().bloodLevel = nil
end

-- After loading a save that was written while the option was lowered.
function RB.recoverVanilla()
    local data = saved()
    if data.bloodLevel then
        bloodOption():setValue(data.bloodLevel)
        data.bloodLevel = nil
    end
end

-- Work that can wait until the next frame is left when this one has cost the mod some milliseconds already: it is only there to be ready when the blood comes down.
local ENOUGH = 3
local began = 0
function RB.beginFrame() began = getTimestampMs() end
function RB.isLate() return getTimestampMs() - began >= ENOUGH end

function RB.hideVanilla(seconds)
    if not RB.enabled() or not optVanilla:getValue() then return end
    if seconds > hideFor then hideFor = seconds end
    lowerVanilla()
end

function RB.updateVanilla(dt)
    -- the blood of somebody who is run over comes before any event tells of it
    local player = getPlayer()
    local vehicle = player and player:getVehicle()
    if vehicle and math.abs(vehicle:getCurrentSpeedKmHour()) > 4 then RB.hideVanilla(3) end
    if hideFor <= 0 then return end
    hideFor = hideFor - dt
    if hideFor <= 0 or not RB.enabled() or not optVanilla:getValue() then
        hideFor = 0
        RB.restoreVanilla()
    else
        lowerVanilla()
    end
end

-- The player's own sandbox choice still scales the mod; "None" turns it off.
local LEVEL_FACTOR = { 0, 0.6, 1, 1.4, 2 }

local function levelFactor()
    return LEVEL_FACTOR[vanillaLevel or bloodOption():getValue()] or 1
end

-- How much rain has fallen since the game was started; 1 washes blood away, that takes about a game hour. A mark
-- remembers the value from when it was made, so nobody has to go through all marks while it rains.
RB.rain = 0
function RB.addRain(seconds) RB.rain = RB.rain + seconds / (getGameTime():getMinutesPerDay() * 2.5) end
function RB.washed(m, tile)
    if not tile.outside then m.dryAt = RB.rain end
    return m.wash + RB.rain - (m.dryAt or RB.rain)
end

function RB.enabled() return optEnabled:getValue() == true and levelFactor() > 0 end
function RB.amount() return optAmount:getValue() * optTotal:getValue() * levelFactor() end
function RB.flowAmount() return optFlow:getValue() * optTotal:getValue() * levelFactor() end

---------------------------------------------------------------- tiles
-- One small record per map tile, so the simulation does not query the game for every drop.

local tiles = {}
local known = 0
local MOST_TILES = 5000    -- then the table is started anew; what still needs a record keeps it
local TILE_REFRESH = 1.5
local LIGHT_REFRESH = 0.2

local function refreshTile(tile)
    tile.checked = RB.now
    local square = getCell():getGridSquare(tile.x, tile.y, tile.z)
    tile.square = square
    if not square then
        tile.solid, tile.water, tile.stairs, tile.outside, tile.box = false, false, false, true, nil
        tile.surfaceAt = nil
        return
    end
    tile.water = square:isWaterSquare()
    tile.solid = square:TreatAsSolidFloor() and not tile.water
    tile.stairs = square:HasStairs()
    tile.outside = square:isOutside()
    -- Floors and furniture change rarely.
    if not tile.surfaceAt or RB.now - tile.surfaceAt > 8 then
        tile.surfaceAt = RB.now
        RB.readSurface(tile, square)
    end
end

function RB.tile(x, y, z)
    local key = ((z + 32) * 1048576 + y) * 1048576 + x
    local tile = tiles[key]
    if not tile then
        if known >= MOST_TILES then tiles, known = {}, 0 end
        known = known + 1
        tile = { x = x, y = y, z = z, light = {}, mat = RB.MATERIALS.Concrete, marks = 0, east = 0, south = 0 }
        tiles[key] = tile
        refreshTile(tile)
    elseif RB.now - tile.checked > TILE_REFRESH then
        refreshTile(tile)
    end
    return tile
end

function RB.floorHeight(tile, x, y)
    if tile.stairs and tile.square then return tile.square:getApparentZ(x - tile.x, y - tile.y) end
    return tile.z
end

-- First tile with a floor or water at or below a point; nil over an unloaded area.
function RB.groundBelow(x, y, z)
    local tx, ty = floor(x), floor(y)
    local top = floor(z + 0.001)
    for tz = top, top - 8, -1 do
        local tile = RB.tile(tx, ty, tz)
        if tile.solid or tile.water then return tile end
    end
    return nil
end


-- A wall is lit by the light of its four corners. Colours: red in the lowest 8 bits, then green, blue.
local WALL_CORNERS = { { 0, 3, 4, 7 }, { 0, 1, 4, 5 } }
local function lightWall(w, square, axis, playerIndex)
    local r, g, b = 0, 0, 0
    local corners = WALL_CORNERS[axis]
    for i = 1, 4 do
        local c = square:getVertLight(corners[i], playerIndex)
        if c < 0 then c = c + 4294967296 end
        r, g, b = r + c % 256, g + floor(c / 256) % 256, b + floor(c / 65536) % 256
    end
    w.fr, w.fg, w.fb = r / 1020, g / 1020, b / 1020
end

-- The light of a wall of a tile. axis 1: its west side, 2: its north side.
function RB.wallLight(tile, axis, playerIndex)
    local light = RB.light(tile, playerIndex)
    if not light[axis] then
        light[axis] = { r = 0, g = 0, b = 0, fr = 0, fg = 0, fb = 0 }
        if tile.square then lightWall(light[axis], tile.square, axis, playerIndex) end
    end
    return light[axis]
end

-- Light and visibility of a tile for one player: record with r, g, b, seen.
function RB.light(tile, playerIndex)
    local light = tile.light[playerIndex]
    if not light then
        light = { at = -100, r = 0, g = 0, b = 0, fr = 0, fg = 0, fb = 0, seen = false }
        tile.light[playerIndex] = light
    end
    if RB.now - light.at > LIGHT_REFRESH or light.at > RB.now then
        light.at = RB.now
        if RB.now - tile.checked > TILE_REFRESH then refreshTile(tile) end
        local square = tile.square
        local info = square and square:getLightInfo(playerIndex)
        -- The floor of a tile that was seen once stays on the screen, darkened by the same light, and so
        -- does the blood on it. What hides it (walls, roofs, furniture, bodies) is decided by depth.
        if info and square:isSeen(playerIndex) then
            light.r, light.g, light.b, light.seen = info:getR(), info:getG(), info:getB(), true
            -- the floor is lit by the light of the corners of its tile
            local r, g, b = 0, 0, 0
            for corner = 0, 3 do
                local c = square:getVertLight(corner, playerIndex)
                if c < 0 then c = c + 4294967296 end
                r, g, b = r + c % 256, g + floor(c / 256) % 256, b + floor(c / 65536) % 256
            end
            light.fr, light.fg, light.fb = r / 1020, g / 1020, b / 1020
            for axis = 1, 2 do
                if light[axis] then lightWall(light[axis], square, axis, playerIndex) end
            end
        else
            light.seen = false
        end
    end
    return light
end

function RB.resetCore()
    RB.now, RB.rain, RB.load = 0, 0, 1
    guardTimer, slowFor, sinceStart = 0, 0, 0
    tiles, known = {}, 0
end
