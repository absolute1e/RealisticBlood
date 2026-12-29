-- Opens the test ground by itself when the game starts, but only if somebody asked for it: launch.ps1 leaves a file in the storage folder of this
-- mod (Zomboid/mod_storage/realisticbloodtest). It is deleted before anything else happens and counts for a few minutes only, so every other start of
-- the game is an ordinary one. If anything is not as expected, the main menu stays as it is.
require "RealisticBloodTest/RBT_Menu"

local T = RealisticBloodTest
local START, BUILD = "autostart.txt", "autobuild.txt"
local FRESH = 20 * 60 * 1000      -- milliseconds
local WAIT = 90                   -- frames of the main menu before it goes on by itself

-- True once: the file is there, was fresh, and is gone now.
local function take(name)
    local store = getModStorage()
    if not store:exists(name) then return false end
    local reader = store:reader(name)
    local line = reader and reader:readLine()
    if reader then reader:close() end
    store:delete(name)
    if store:exists(name) then
        T.log("the file " .. name .. " could not be deleted, nothing is started by itself")
        return false
    end
    local age = getTimestampMs() - (tonumber(line or "") or 0)
    if age < -60000 or age > FRESH then
        T.log("the file " .. name .. " is too old")
        return false
    end
    return true
end

local function leave(name)
    local writer = getModStorage():writer(name)
    writer:write(string.format("%.0f", getTimestampMs()))
    writer:close()
end

---------------------------------------------------------------- main menu

local function listed()
    for _, c in ipairs(ChallengeList or {}) do if c == T then return true end end
    return false
end

local function ready()
    local main = MainScreen and MainScreen.instance
    return main and not main.inGame and main.desc and listed() and MapSpawnSelect and MapSpawnSelect.instance and CharacterCreationMain and CharacterCreationMain.instance
        and CharacterCreationProfession and CharacterCreationProfession.instance and ChallengeData and LoadingQueueState and true or false
end

-- The same steps as New Game, Challenge, and Play on the last page of the character, without the pages.
local function start()
    local main = MainScreen.instance
    leave(BUILD)
    getWorld():setGameMode(T.gameMode)
    main:setDefaultSandboxVars()
    ChallengeData.chosenChallenge = T
    local name = ZombRand(100000) .. ZombRand(100000) .. ZombRand(100000)
    doChallenge(T)
    getWorld():setWorld(name)
    createWorld(name)
    MapSpawnSelect.instance:useDefaultSpawnRegion()
    MapSpawnSelect.instance:saveGenParams()
    -- a matter of looks only
    pcall(function() CharacterCreationMain.instance:randomGenericOutfit() end)
    GameWindow.doRenderEvent(false)
    forceChangeState(LoadingQueueState.new())
end

local frames = nil

Events.OnMainMenuEnter.Add(function() frames = 0 end)

Events.OnFETick.Add(function()
    if not frames then return end
    frames = frames + 1
    if frames < WAIT then return end
    if not ready() then
        -- the menu may still be on its way; after a while it is left alone
        if frames > WAIT * 20 then frames = nil end
        return
    end
    frames = nil
    local fine, wanted = pcall(take, START)
    if not fine then return T.log("start by itself: " .. tostring(wanted)) end
    if not wanted then return end
    T.log("start by itself: opening the test ground")
    local went, err = pcall(start)
    if not went then T.log("FAILED to start by itself: " .. tostring(err) .. ". New Game, Challenges, " .. T.gameMode) end
end)

---------------------------------------------------------------- measuring without anybody at the computer

-- auto.ps1 leaves one more file with one line: the time, then "wait=150 control=on quit=2" (seconds from the ground being ready to "Load", whether the control runs, seconds
-- from its end to leaving the game). Without this file nothing below happens.
local LOAD = "autoload.txt"
local CLICK = 20000               -- milliseconds from the end of loading to going into the world

local function orders()
    local store = getModStorage()
    if not store:exists(LOAD) then return nil end
    local reader = store:reader(LOAD)
    local line = reader and reader:readLine() or ""
    if reader then reader:close() end
    local age = getTimestampMs() - (tonumber(string.match(line, "^%d+") or "") or 0)
    if age < -60000 or age > FRESH then return nil end
    return { wait = tonumber(string.match(line, "wait=(%d+)") or "") or 150, quit = tonumber(string.match(line, "quit=(%d+)") or "") or 2, control = not string.find(line, "control=off", 1, true) }
end

-- Every five seconds a line says what is being waited for, so that whoever reads the log sees where it stands. While "Load" runs its own line comes every five seconds, and
-- nothing is added to what it measures.
local EACH = 5000
local told = 0
local function stage(text)
    local now = getTimestampMs()
    if now - told < EACH then return end
    told = now
    T.log("AUTO stage: " .. text)
end

-- The click after loading. While the world loads, the game keeps OnRenderTick back until its loading thread has ended, so this runs neither too early nor beside it. Then the
-- game goes on from the loading screen the way it does after a click: to the state the loading screen itself names as the next one.
local click = nil

local function endClick()
    if not click then return end
    click = nil
    GameWindow.doRenderEvent(false)
end

Events.OnGameTimeLoaded.Add(function()
    local fine, wanted = pcall(function() return getModStorage():exists(BUILD) and orders() end)
    if not (fine and wanted) then return end
    click = {}
    GameWindow.doRenderEvent(true)
end)

Events.OnRenderTick.Add(function()
    if not click then return end
    click.at = click.at or getTimestampMs() + CLICK
    if getTimestampMs() < click.at then return stage("loaded, going into the world soon") end
    endClick()
    T.log("AUTO goes into the world without a click")
    local fine, err = pcall(function() forceChangeState(GameLoadingState.new():redirectState()) end)
    if not fine then T.log("AUTO FAILED: " .. tostring(err)) end
end)

-- The pause in the world. At every start the game opens its survival guide, and that sets the speed of the game to nothing until somebody closes it. Here it is closed as its
-- own button does it, and whatever else holds the game is ended by the speed control. Once a second until the game goes on; OnTick does not come in a pause, this event does.
local awake = nil                 -- there while nobody is at the computer

Events.OnGameStart.Add(function()
    endClick()
    local fine, wanted = pcall(function() return getModStorage():exists(BUILD) and orders() end)
    awake = fine and wanted and { tries = 0, next = 0, pauses = 0 } or nil
end)

Events.OnTickEvenPaused.Add(function()
    if not awake or not T.active() or not isGamePaused() then return end
    local now = getTimestampMs()
    stage("in the world, paused")
    if now < awake.next then return end
    awake.next = now + 1000
    awake.since = awake.since or now
    awake.tries = awake.tries + 1
    local guide = SurvivalGuide and SurvivalGuide.instance
    local open = guide and guide:isVisible()
    if awake.tries == 1 then T.log("AUTO pause: the survival guide is " .. (open and "open" or "closed")) end
    if open then pcall(function() guide:setVisible(false) end) end
    setGameSpeed(1)
    getGameTime():setMultiplier(1)
end)

local auto = nil

Events.OnTick.Add(function()
    if awake and awake.since then
        -- a frame of the world: the game goes on
        T.log(string.format("AUTO the game goes on, %.1f s after the pause was seen, tries %d", (getTimestampMs() - awake.since) / 1000, awake.tries))
        if auto and auto.runs then awake.pauses = awake.pauses + 1 end
        awake.since, awake.tries, awake.next = nil, 0, 0
    end
    if not auto then
        if awake then stage("in the world, building") end
        return
    end
    local now = getTimestampMs()
    if auto.quitAt then
        if now < auto.quitAt then return stage("measured, leaving soon") end
        auto, awake = nil, nil
        T.log("AUTO leaves the game")
        -- the same as "Quit to desktop" of the menu
        setGameSpeed(1)
        pauseSoundAndMusic()
        setShowPausedMessage(true)
        getCore():quitToDesktop()
    elseif auto.runs then
        if T.loadText() then return end
        T.log("AUTO end, pauses while it measured: " .. (awake and awake.pauses or 0))
        auto.quitAt = now + auto.quit * 1000
    elseif now >= auto.at then
        auto.runs = true
        T.startLoad(auto.control)
    else
        stage(string.format("ready, %d s until the measuring", (auto.at - now) / 1000))
    end
end)

---------------------------------------------------------------- in the game

-- Asked by the menu when the world is there: build without a question, and have everything in hand when it is done.
function T.autoBuild()
    local fine, wanted = pcall(take, BUILD)
    if not (fine and wanted) then return false end
    local read, plan = pcall(orders)
    getModStorage():delete(LOAD)
    T.onBuilt = function()
        T.startSeries()
        T.say("Ready", T.keyOf("RBTest_Menu"))
        T.wake()
        if read and plan then
            auto = plan
            auto.at = getTimestampMs() + auto.wait * 1000
            T.log(string.format("AUTO waits %d s, control %s", auto.wait, auto.control and "on" or "off"))
        end
    end
    T.build()
    return true
end

return T
