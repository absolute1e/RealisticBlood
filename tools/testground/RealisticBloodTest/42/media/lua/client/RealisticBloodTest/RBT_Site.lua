-- The test ground: where it is, what it looks like, how it is built.
--
-- It is a challenge of its own, so its saves lie in a folder of their own and it can never touch an ordinary game: everything here asks
-- T.active() first. The place is an open field west of a straight road; the ground plan was checked against the map files of 42.23.
RealisticBloodTest = RealisticBloodTest or {}
local T = RealisticBloodTest

T.VERSION = "1.2"
T.id = "RealisticBloodTest"
T.gameMode = "Realistic Blood Test"
T.world = "Muldraugh, KY"
T.image = "media/lua/client/Challenge/in_the_woods.png"
T.zombiesMinPerChunk, T.zombiesMaxPerChunk = 0, 0

local floor = math.floor
local X0, Y0 = 7728, 10300        -- north-west corner
local SIZE, STEP = 12, 14         -- of a plot, and from one to the next
local PAD = X0 + 4 * STEP + 2     -- the asphalt between the plots and the road
local ROAD = 7796                 -- first tile of the road
T.x, T.y, T.z = X0 + 27, Y0 + 13, 0

local ASPHALT = { "blends_street_01_80", "blends_street_01_85", "blends_street_01_86", "blends_street_01_87" }
local GRASS = { "blends_natural_01_16", "blends_natural_01_21", "blends_natural_01_22", "blends_natural_01_23" }
local BOARDS = { "floors_interior_tilesandwood_01_42" }
local LIGHT = { "floors_interior_tilesandwood_01_12" }
local DARK = { "floors_interior_tilesandwood_01_39" }
local CONCRETE = { "floors_exterior_street_01_0" }
local CARPET = { "floors_interior_carpet_01_11" }

-- zombie, player: where they stand, counted from the corner of the plot. On open floor the shot goes west, at a wall north.
T.plots = {
    { id = "asphalt", name = "Асфальт", col = 0, row = 0, floor = ASPHALT },
    { id = "grass", name = "Трава (с юга с пучками)", col = 1, row = 0, floor = GRASS },
    { id = "boards", name = "Доски", col = 2, row = 0, floor = BOARDS },
    { id = "light-tiles", name = "Светлая плитка", col = 3, row = 0, floor = LIGHT },
    { id = "dark-tiles", name = "Тёмная плитка", col = 0, row = 1, floor = DARK },
    { id = "concrete", name = "Бетон", col = 1, row = 1, floor = CONCRETE },
    { id = "carpet", name = "Ковёр", col = 2, row = 1, floor = CARPET },
    { id = "border", name = "Граница четырёх полов", col = 3, row = 1 },
    { id = "wall", name = "Стена", col = 0, row = 2, floor = CONCRETE, zombie = { 5, 3, 0 }, player = { 5, 8, 0 } },
    { id = "fence", name = "Сетчатый забор", col = 1, row = 2, floor = CONCRETE, zombie = { 5, 6, 0 }, player = { 5, 11, 0 } },
    { id = "window", name = "Окно", col = 2, row = 2, floor = CONCRETE, zombie = { 5, 3, 0 }, player = { 5, 8, 0 } },
    { id = "upstairs", name = "Второй этаж, край", col = 3, row = 2, floor = CONCRETE, zombie = { 2, 7, 1 }, player = { 2, 3, 1 } },
}
for _, p in ipairs(T.plots) do
    p.x, p.y = X0 + p.col * STEP, Y0 + p.row * STEP
    p.zombie, p.player = p.zombie or { 4, 6, 0 }, p.player or { 9, 6, 0 }
    p.open = p.row < 2
end

---------------------------------------------------------------- where we are

-- Only in the game this mod made for itself.
function T.active()
    if isClient() then return false end
    local core = getCore()
    if core:isChallenge() and core:getChallengeID() == T.id then return true end
    return tostring(core:getGameMode()) == T.gameMode
end

function T.say(text)
    local p = getPlayer()
    if p then p:Say(text) end
end

function T.log(text) print("[RBTEST] " .. text) end

function T.plotAt(x, y)
    x, y = floor(x), floor(y)
    for _, p in ipairs(T.plots) do
        if x >= p.x and x < p.x + SIZE and y >= p.y and y < p.y + SIZE then return p end
    end
    return nil
end

function T.placeName(x, y)
    local p = T.plotAt(x, y)
    if p then return p.id end
    if floor(x) >= PAD and floor(x) < ROAD and floor(y) >= Y0 and floor(y) < Y0 + 3 * STEP then return "parking" end
    if floor(x) >= ROAD and floor(x) < ROAD + 12 then return "road" end
    return "field"
end

-- The part of the map that belongs to the test ground, with some room for what flies out of it.
T.area = { x1 = X0 - 20, y1 = Y0 - 20, x2 = ROAD + 24, y2 = Y0 + 3 * STEP + 20 }

---------------------------------------------------------------- building

local function pick(list, x, y) return list[(x * 7 + y * 13) % #list + 1] end

local function floorOf(x, y)
    if x >= PAD and x < ROAD then return pick(ASPHALT, x, y) end
    local p = T.plotAt(x, y)
    if not p then return nil end
    if p.floor then return pick(p.floor, x, y) end
    -- four floors that meet in the middle, where the zombie stands
    local west, north = x < p.x + 5, y < p.y + 6
    return pick(west and (north and BOARDS or LIGHT) or (north and ASPHALT or GRASS), x, y)
end

local function strip(square)
    local objects = square:getObjects()
    for i = objects:size() - 1, 0, -1 do
        local object = objects:get(i)
        if object and not object:isFloor() then square:RemoveTileObject(object) end
    end
end

local function put(square, sprite) square:AddTileObject(IsoObject.new(getCell(), square, sprite)) end

local function ground(x, y)
    local square = getCell():getGridSquare(x, y, 0)
    if not square then return false end
    strip(square)
    square:disableErosion()
    local sprite = floorOf(x, y)
    if sprite then square:addFloor(sprite) end
    -- the southern half of the grass has tufts, always the same ones
    local p = T.plotAt(x, y)
    if p and p.id == "grass" and y >= p.y + 7 and (x * 5 + y * 3) % 7 < 3 then put(square, "blends_grassoverlays_01_" .. (x + y) % 6) end
    return true
end

local function wall(x, y, z, sprite)
    local square = getCell():getGridSquare(x, y, z)
    if not square then return end
    put(square, sprite)
    square:RecalcAllWithNeighbours(true)
end

local function plot(id)
    for _, p in ipairs(T.plots) do if p.id == id then return p end end
end

local SIDING_W, SIDING_N, SIDING_WINDOW = "walls_exterior_house_01_32", "walls_exterior_house_01_33", "walls_exterior_house_01_41"

local function buildWall()
    local p = plot("wall")
    for i = 1, 10 do wall(p.x + i, p.y + 2, 0, SIDING_N) end
    for j = 2, 8 do wall(p.x + 1, p.y + j, 0, SIDING_W) end
end

local function buildFence()
    local p = plot("fence")
    for i = 0, 11 do wall(p.x + i, p.y + 6, 0, i % 2 == 0 and "fencing_01_56" or "fencing_01_57") end
end

local function buildWindow()
    local p = plot("window")
    for i = 1, 10 do
        local isWindow = i == 5 or i == 8
        wall(p.x + i, p.y + 2, 0, isWindow and SIDING_WINDOW or SIDING_N)
        if isWindow then
            local square = getCell():getGridSquare(p.x + i, p.y + 2, 0)
            square:AddSpecialObject(IsoWindow.new(getCell(), square, getSprite("fixtures_windows_01_25"), true))
            square:RecalcAllWithNeighbours(true)
        end
    end
end

-- Six by six tiles upstairs, open to the south, with stairs on the east side that go up to the west.
local function buildHouse()
    local p = plot("upstairs")
    for i = 0, 5 do wall(p.x + i, p.y + 2, 0, SIDING_N) end
    for j = 2, 7 do wall(p.x, p.y + j, 0, SIDING_W) end
    for j = 2, 7 do
        for i = 0, 5 do
            local square = getCell():getGridSquare(p.x + i, p.y + j, 1) or getCell():createNewGridSquare(p.x + i, p.y + j, 1, true)
            if square then square:addFloor(BOARDS[1]) end
        end
    end
    for level = 0, 2 do
        local square = getCell():getGridSquare(p.x + 8 - level, p.y + 4, 0)
        square:AddStairs(false, level, "fixtures_stairs_01_" .. level, "carpentry_02_94", {})
        square:RecalcAllWithNeighbours(true)
    end
end

-- A car that starts at once: whole, full tank, the key in the player's pocket.
function T.car()
    local square = getCell():getGridSquare(PAD + 5, Y0 + 21, 0)
    if not square then return false end
    if T.lastCar then
        pcall(function() T.lastCar:permanentlyRemove() end)
        T.lastCar = nil
    end
    local car = addVehicleDebug("Base.CarNormal", IsoDirections.N, 0, square)
    if not car then return false end
    car:repair()
    local tank = car:getPartById("GasTank")
    if tank then tank:setContainerContentAmount(tank:getContainerCapacity()) end
    local key = car:createVehicleKey()
    if key then getPlayer():getInventory():AddItem(key) end
    T.lastCar = car
    return true
end

local work = nil      -- while it is being built: the tiles and what comes after them

local LATER = {
    { "wall", buildWall }, { "fence", buildFence }, { "window", buildWindow }, { "house", buildHouse },
    { "car", function() if not T.car() then T.log("the car could not be placed") end end },
}

function T.isBuilt() return getGameTime():getModData().RealisticBloodTest ~= nil end

function T.build()
    if not T.active() or T.isBuilt() or work then return end
    local p = getPlayer()
    if math.abs(p:getX() - T.x) > 40 or math.abs(p:getY() - T.y) > 40 then return T.say("Сначала вернитесь на место старта") end
    work = { tiles = {}, at = 1, later = 1, missing = 0, failed = 0 }
    for y = Y0 - 3, Y0 + 3 * STEP + 1 do
        for x = X0 - 3, ROAD - 1 do work.tiles[#work.tiles + 1] = { x, y } end
    end
    T.log("building, " .. #work.tiles .. " tiles")
    T.say("Строю площадку, подождите несколько секунд")
end

local function fail(what, err)
    work.failed = work.failed + 1
    if work.failed <= 5 then T.log("FAILED " .. what .. ": " .. tostring(err)) end
end

-- Some tiles in every frame, so that the game does not stand still.
function T.buildStep()
    if not work then return end
    if work.at <= #work.tiles then
        for _ = 1, 40 do
            local t = work.tiles[work.at]
            if not t then break end
            work.at = work.at + 1
            local fine, there = pcall(ground, t[1], t[2])
            if not fine then fail("tile " .. t[1] .. " " .. t[2], there) elseif not there then work.missing = work.missing + 1 end
        end
        return
    end
    local step = LATER[work.later]
    if step then
        work.later = work.later + 1
        local fine, err = pcall(step[2])
        if not fine then fail(step[1], err) end
        return
    end
    local missing, failed = work.missing, work.failed
    work = nil
    getGameTime():getModData().RealisticBloodTest = T.VERSION
    T.log("built, tiles that were not loaded: " .. missing .. ", errors: " .. failed)
    T.clear()
    local after = T.onBuilt
    T.onBuilt = nil
    if after and missing + failed == 0 then return after() end
    T.say(missing + failed == 0 and "Площадка готова. Правая кнопка мыши: меню «Тест крови»" or "Площадка построена не полностью, пришлите console.txt")
end

---------------------------------------------------------------- day, weather, no zombies

local function option(name, value)
    local o = getSandboxOptions():getOptionByName(name)
    if o then o:setValue(value) end
end

-- 2: always day, 3: always night
function T.setNight(night)
    T.night = night
    option("DayNightCycle", night and 3 or 2)
    T.log(night and "night" or "day")
end

function T.calm()
    local count = getSandboxOptions():getOptionByName("Zombies")
    if count and count:getValue() == 6 then count:setValue(5) end
    option("ClimateCycle", 2)
    option("FogCycle", 2)
    getClimateManager():stopWeatherAndThunder()
end

---------------------------------------------------------------- the challenge

function T.OnInitWorld()
    -- not 6, "none": then the game refuses to make any zombie, also those of the menu. With the multipliers at zero there are none of its own.
    SandboxVars.Zombies = 5
    if SandboxVars.ZombieConfig then
        SandboxVars.ZombieConfig.PopulationMultiplier = 0
        SandboxVars.ZombieConfig.PopulationStartMultiplier = 0
        SandboxVars.ZombieConfig.PopulationPeakMultiplier = 0
    end
    SandboxVars.DayNightCycle, SandboxVars.ClimateCycle, SandboxVars.FogCycle = 2, 2, 2
    SandboxVars.StartMonth, SandboxVars.StartTime = 7, 2
    SandboxVars.Helicopter, SandboxVars.MetaEvent, SandboxVars.ErosionSpeed = 1, 1, 5
end
function T.Render() end
function T.AddPlayer() end
function T.RemovePlayer() end

Events.OnChallengeQuery.Add(function()
    addChallenge(T)
    T.name = T.gameMode      -- the game uses the name as the mode for a moment, so it has to be one that can be a folder
    T.description = "Площадка для проверки мода Realistic Blood: асфальт, трава, доски, плитка, бетон, ковёр, стена, забор, окно, второй этаж и машина. Отдельное сохранение, обычные игры не затрагивает."
end)

return T
