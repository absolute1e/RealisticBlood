-- Realistic Blood: shared state, settings and small helpers.
require "PZAPI/ModOptions"

RealisticBlood = RealisticBlood or {}
local RB = RealisticBlood

RB.VERSION = "2.2.1"
RB.now = 0            -- seconds of unpaused play time since the world was loaded
RB.raining = false

-- Which side a right-handed swing throws blood to: 1 = to the attacker's left, -1 = to the right.
RB.SWING_SIDE = 1

local floor, sin, cos, sqrt, abs = math.floor, math.sin, math.cos, math.sqrt, math.abs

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

local QUALITY = {
    { particles = 160, spots = 250,  cells = 900, faces = 90 },
    { particles = 320, spots = 550,  cells = 1800, faces = 220 },
    { particles = 600, spots = 1200, cells = 3200, faces = 420 },
}

local options = PZAPI.ModOptions:create("RealisticBlood", getText("UI_RB_Title"))
local optEnabled = options:addTickBox("enabled", getText("UI_RB_Enabled"), true, getText("UI_RB_Enabled_tip"))
local optTotal = options:addSlider("total", getText("UI_RB_Total"), 0.2, 2, 0.1, 1.0, getText("UI_RB_Total_tip"))
local optAmount = options:addSlider("amount", getText("UI_RB_Amount"), 0.2, 2.5, 0.1, 1.0, getText("UI_RB_Amount_tip"))
local optFlow = options:addSlider("flow", getText("UI_RB_Flow"), 0.2, 2.5, 0.1, 1.0, getText("UI_RB_Flow_tip"))
local optPool = options:addSlider("poolSize", getText("UI_RB_Pool"), 0.3, 2, 0.1, 1.0, getText("UI_RB_Pool_tip"))
local optTile = options:addSlider("tileLimit", getText("UI_RB_Tile"), 0.2, 1, 0.05, 0.5, getText("UI_RB_Tile_tip"))
local optGrow = options:addSlider("growSpeed", getText("UI_RB_Grow"), 0.5, 3, 0.1, 1.0, getText("UI_RB_Grow_tip"))
local optRange = options:addSlider("range", getText("UI_RB_Range"), 0.3, 2, 0.1, 1.0, getText("UI_RB_Range_tip"))
local optDry = options:addSlider("dryHours", getText("UI_RB_Dry"), 1, 48, 1, 8, getText("UI_RB_Dry_tip"))
local optVanilla = options:addTickBox("hideVanilla", getText("UI_RB_HideVanilla"), true, getText("UI_RB_HideVanilla_tip"))
local optWalls = options:addTickBox("walls", getText("UI_RB_Walls"), true, getText("UI_RB_Walls_tip"))
local optWallAmount = options:addSlider("wallAmount", getText("UI_RB_WallAmount"), 0, 2, 0.1, 1.0, getText("UI_RB_WallAmount_tip"))
local optQuality = options:addComboBox("quality", getText("UI_RB_Quality"), getText("UI_RB_Quality_tip"))
optQuality:addItem("UI_RB_Quality_Low", false)
optQuality:addItem("UI_RB_Quality_Medium", true)
optQuality:addItem("UI_RB_Quality_High", false)

function RB.limits() return QUALITY[optQuality:getValue()] or QUALITY[2] end

-- Game hours in seconds of RB.now, which runs faster with the game when time is sped up.
local function hours(h) return h * getGameTime():getMinutesPerDay() * 2.5 end
function RB.drySeconds() return hours(optDry:getValue()) end
function RB.wallsEnabled() return optWalls:getValue() and optWallAmount:getValue() > 0 end
function RB.wallAmount() return optWallAmount:getValue() end
function RB.poolSize() return optPool:getValue() end
function RB.tileLimit() return optTile:getValue() end   -- share of a tile that puddles may cover
function RB.growSpeed() return optGrow:getValue() end
function RB.range() return optRange:getValue() end

---------------------------------------------------------------- vanilla blood
-- The game throws its own blood while the sandbox option "BloodLevel" is above 1. There is no switch
-- for a single effect, so the option is lowered only during a fight and put back right after it.
-- It is also put back whenever the game is paused or saved from Lua. The player's own value is kept
-- in the save's mod data meanwhile, so it survives even a crash or a closed window mid-fight.

local vanillaLevel = nil
local hideFor = 0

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

function RB.restoreVanilla()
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

function RB.hideVanilla(seconds)
    if not RB.enabled() or not optVanilla:getValue() then return end
    if seconds > hideFor then hideFor = seconds end
    lowerVanilla()
end

function RB.updateVanilla(dt)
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

-- Blood keeps its shape when it dries: it only gets darker and a little fainter.
function RB.dryAlpha(born)
    local dry = RB.drySeconds()
    return 1 - 0.3 * math.max(0, math.min(1, (RB.now - born - dry * 0.4) / (dry * 0.6)))
end

-- How much of a mark rain washes away in some seconds; 1 = all of it.
function RB.washing(seconds) return seconds / hours(1) end

-- Grows whenever marks or puddles are removed and the lists of them are closed up.
RB.removed = 0

function RB.enabled() return optEnabled:getValue() == true and levelFactor() > 0 end
function RB.amount() return optAmount:getValue() * optTotal:getValue() * levelFactor() end
function RB.flowAmount() return optFlow:getValue() * optTotal:getValue() * levelFactor() end

---------------------------------------------------------------- tiles
-- One small record per map tile, so the simulation does not query the game for every drop.

local tiles = {}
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
        tile = { x = x, y = y, z = z, light = {}, mat = RB.MATERIALS.Concrete }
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


-- Light and visibility of a tile for one player: record with r, g, b, seen.
function RB.light(tile, playerIndex)
    local light = tile.light[playerIndex]
    if not light then
        light = { at = -100, r = 0, g = 0, b = 0, seen = false, hidden = 0 }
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
            -- Walls the game hides so that the player can be seen: 1 = north, 2 = west, 3 = both.
            light.hidden = square:getPlayerCutawayFlag(playerIndex, getTimestampMs())
        else
            light.seen = false
        end
    end
    return light
end

---------------------------------------------------------------- stains that stay in the save
-- Permanent marks use the game's own floor blood: it is saved with the map, fades with time and can
-- be cleaned. Each batch redraws a map chunk, so marks are collected and added a few times a second.

local stainQueue = {}
local stainTimer = 0
local stainShift = {}

local STAIN_NAMES = { "small", "med", "large" }

local function stainOffset(kind)
    local shift = stainShift[kind]
    if shift then return shift end
    local group, index = 1, kind + 1
    if kind >= 16 then group, index = 3, kind - 15 elseif kind >= 8 then group, index = 2, kind - 7 end
    shift = { 0, 0 }
    local texture = getTexture("blood_floor_" .. STAIN_NAMES[group] .. "_0" .. index)
    if texture then
        -- The game draws these up and left of the point it is given; shift the point to compensate.
        local sx = texture:getWidth() / 2 - texture:getOffsetX()
        local sy = texture:getHeight() / 2 - texture:getOffsetY()
        shift[1] = (sx / 64 + sy / 32) / 2
        shift[2] = (sy / 32 - sx / 64) / 2
    end
    stainShift[kind] = shift
    return shift
end

function RB.stain(x, y, z, group)
    if #stainQueue >= 200 then return end
    local kind
    if group == 3 then kind = 16 + ZombRand(4) elseif group == 2 then kind = 8 + ZombRand(8) else kind = ZombRand(8) end
    stainQueue[#stainQueue + 1] = { x, y, z, kind }
end

local function placeStain(x, y, z, kind)
    local square = getCell():getGridSquare(floor(x), floor(y), floor(z))
    if not square then return end
    local shift = stainOffset(kind)
    local sx, sy = x + shift[1], y + shift[2]
    if floor(sx) ~= floor(x) or floor(sy) ~= floor(y) then
        local other = getCell():getGridSquare(floor(sx), floor(sy), floor(z))
        if other and other:isSolidFloor() and not square:isBlockedTo(other) then
            square = other
        else
            return -- the picture would end up on the other side of a wall or over an edge
        end
    end
    local chunk = square:getChunk()
    if chunk then chunk:addBloodSplat(sx, sy, z, kind) end
end

function RB.updateStains(dt)
    stainTimer = stainTimer + dt
    if stainTimer < 0.2 or #stainQueue == 0 then return end
    stainTimer = 0
    local queue = stainQueue
    stainQueue = {}
    for i = 1, #queue do
        if i <= 60 then
            local s = queue[i]
            placeStain(s[1], s[2], s[3], s[4])
        else
            stainQueue[#stainQueue + 1] = queue[i]
        end
    end
end

-- Blood on a wall. Only north and west walls of a tile have a face the camera can see.
local WALL_W = { 0, 1, 2, 3, 8, 9, 10, 11, 16, 17, 18, 19 }
local WALL_N = { 4, 5, 6, 7, 12, 13, 14, 15, 20, 21, 22, 23 }

function RB.wallStain(tile, north)
    if not RB.wallsEnabled() or not tile.square then return end
    local field = north and "wallN" or "wallW"
    if tile[field] and RB.now - tile[field] < 5 then return end
    tile[field] = RB.now
    local ids = north and WALL_N or WALL_W
    local id = ids[ZombRand(#ids) + 1]
    local flag = north and IsoFlagType.cutN or IsoFlagType.cutW
    tile.square:DoSplat("overlay_blood_wall_01_" .. id, false, flag, 0, 0, 1)
end

function RB.resetCore()
    RB.now = 0
    tiles = {}
    stainQueue = {}
    stainTimer = 0
end
