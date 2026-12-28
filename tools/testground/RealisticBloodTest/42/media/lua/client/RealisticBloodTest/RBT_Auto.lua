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

---------------------------------------------------------------- in the game

-- Asked by the menu when the world is there: build without a question, and have everything in hand when it is done.
function T.autoBuild()
    local fine, wanted = pcall(take, BUILD)
    if not (fine and wanted) then return false end
    T.onBuilt = function()
        T.give(T.WEAPONS[1])
        T.give(T.WEAPONS[2])
        T.standard()
        T.say("Готово! Стреляй, жди 2 секунды, клавиша End: следующий участок. Меню: правая кнопка, «Тест крови»")
    end
    T.build()
    return true
end

return T
