-- The menu, the keys (RBT_Keys), the line that says where one is, and the question before anything is built.
require "RealisticBloodTest/RBT_Test"
require "RealisticBloodTest/RBT_Load"

local T = RealisticBloodTest

local function sub(context, name)
    local option = context:addOption(name, nil, nil)
    local menu = ISContextMenu:getNew(context)
    context:addSubMenu(option, menu)
    return menu
end

local function ask()
    if not T.active() or T.isBuilt() then return end
    local w, h = 460, 190
    local core = getCore()
    local text = T.text("Ask1") .. "\n" .. T.text("Ask2") .. "\n" .. T.text("Ask3")
    local dialog = ISModalDialog:new((core:getScreenWidth() - w) / 2, (core:getScreenHeight() - h) / 2, w, h, text, true, nil, function(_, button)
        if button.internal == "YES" then T.build() else T.say("NotBuilt") end
    end)
    dialog:initialise()
    dialog:addToUIManager()
end

local function fill(context)
    local menu = sub(context, T.text("Menu"))
    if not T.isBuilt() then
        menu:addOption(T.text("Menu_Build"), nil, ask)
        return
    end
    menu:addOption(T.text("Menu_Standard"), nil, function() T.standard() end)
    menu:addOption(T.text("Menu_Series"), nil, function() T.startSeries() end)
    menu:addOption(T.text("Menu_Load"), nil, function() T.startLoad() end)
    menu:addOption(T.text("Menu_Next", T.keyOf("RBTest_Next")), nil, function() T.next() end)
    menu:addOption(T.text("Menu_Clear"), nil, function()
        T.clear()
        T.say("Clean")
    end)

    local places = sub(menu, T.text("Menu_Go"))
    for _, p in ipairs(T.plots) do
        places:addOption(T.nameOf(p), nil, function()
            T.go(p)
            T.log("place " .. p.id)
        end)
    end

    local here = T.nearest()
    local zombies = sub(menu, T.text("Menu_Zombies", T.nameOf(here)))
    for _, pose in ipairs(T.POSES) do
        local counts = sub(zombies, T.text("Pose_" .. pose.text))
        for _, n in ipairs({ 1, 5, 10, 30 }) do counts:addOption(tostring(n), nil, function() T.spawn(here, pose.id, n) end) end
    end

    local weapons = sub(menu, T.text("Menu_Weapons"))
    for _, w in ipairs(T.WEAPONS) do weapons:addOption(T.text("Weapon_" .. w.id), nil, function() T.give(w) end) end

    menu:addOption(T.text("Menu_Car"), nil, function() T.say(T.car() and "CarReady" or "CarFailed") end)

    local function switch(name, on, set)
        local option = menu:addOption(name, nil, function() set(not on) end)
        menu:setOptionChecked(option, on)
    end
    switch(T.text("Menu_God"), T.god == true, T.setGod)
    switch(T.text("Menu_Attack"), T.attack == true, T.setAttack)
    switch(T.text("Menu_Night"), T.night == true, T.setNight)
end

Events.OnFillWorldObjectContextMenu.Add(function(_, context, _, test)
    if test or not T.active() then return end
    fill(context)
end)

Events.OnKeyPressed.Add(function(key)
    local core = getCore()
    local forNext, forMenu = core:isKey("RBTest_Next", key), core:isKey("RBTest_Menu", key)
    if not (forNext or forMenu) or not T.active() or not getPlayer() or not T.isBuilt() then return end
    if forNext then return T.next() end
    fill(ISContextMenu.get(0, getMouseX(), getMouseY()))
end)

-- The line at the top of the screen.
local line, second, lineAt = nil, nil, 0
Events.OnPostUIDraw.Add(function()
    if not T.active() or not getPlayer() or not T.isBuilt() then return end
    local now = getTimestampMs()
    if now - lineAt > 300 then
        lineAt = now
        local fine, text = pcall(T.hintText)
        line = fine and text or nil
        second = T.loadText() or T.seriesText()
    end
    if line then getTextManager():DrawStringCentre(UIFont.Medium, getCore():getScreenWidth() / 2, 44, line, 1, 1, 0.75, 1) end
    if second then getTextManager():DrawStringCentre(UIFont.Medium, getCore():getScreenWidth() / 2, 70, second, 1, 0.75, 0.45, 1) end
end)

---------------------------------------------------------------- the camera must not move while somebody aims

local PAN = "camera.txt"      -- in the storage folder of this mod while the option of the player is changed

function T.holdCamera()
    local core = getCore()
    if not core:getOptionPanCameraWhileAiming() then return end
    local writer = getModStorage():writer(PAN)
    writer:write("true")
    writer:close()
    core:setOptionPanCameraWhileAiming(false)
    T.log("the camera stays still while aiming, the option is put back in the main menu")
end

function T.releaseCamera()
    local store = getModStorage()
    if not store:exists(PAN) then return end
    getCore():setOptionPanCameraWhileAiming(true)
    getCore():saveOptions()
    store:delete(PAN)
    T.log("the option of the camera is as it was")
end

-- Also when the game was closed in the middle of a test: the menu comes before every game.
Events.OnMainMenuEnter.Add(function()
    local fine, err = pcall(T.releaseCamera)
    if not fine then T.log("camera: " .. tostring(err)) end
end)

---------------------------------------------------------------- the pause after loading

-- For some seconds after the ground is ready a pause is ended at once; later it belongs to the player.
local wakeUntil, asked = nil, false
function T.wake() wakeUntil, asked = getTimestampMs() + 6000, false end

Events.OnTickEvenPaused.Add(function()
    if not wakeUntil or not T.active() then return end
    if getTimestampMs() > wakeUntil then
        wakeUntil = nil
        return
    end
    if not isGamePaused() then return end
    setGameSpeed(1)
    getGameTime():setMultiplier(1)
    if isGamePaused() and not asked then
        asked = true
        T.say("Unpause")
    end
end)

Events.OnWeaponHitCharacter.Add(function(attacker, target, weapon) T.onHit(attacker, target, weapon) end)
Events.OnTick.Add(function() T.onTick() end)

-- Skills at the top, so that every shot of a comparison hits the same way.
local function train(player)
    for _, perk in ipairs({ Perks.Aiming, Perks.Reloading }) do
        for _ = player:getPerkLevel(perk), 9 do player:LevelPerk(perk) end
    end
end

Events.OnGameStart.Add(function()
    if not T.active() then return end
    T.setNight(false)
    T.calm()
    T.setGod(true)
    local steady, why = pcall(T.holdCamera)
    if not steady then T.log("camera: " .. tostring(why)) end
    local player = getPlayer()
    player:setUnlimitedAmmo(true)
    player:setUnlimitedEndurance(true)
    local fine, err = pcall(train, player)
    if not fine then T.log("skills: " .. tostring(err)) end
    T.log(string.format("test ground %s | mode %s | blood mod %s | built %s", T.VERSION, T.mode(), T.bloodVersion(), T.isBuilt() and "yes" or "no") .. string.format(" | keys: next %s, menu %s", T.keyOf("RBTest_Next"), T.keyOf("RBTest_Menu")))
    -- the map around needs a moment
    local wait = 90
    local function later()
        wait = wait - 1
        if wait > 0 then return end
        Events.OnTick.Remove(later)
        if T.isBuilt() or not (T.autoBuild and T.autoBuild()) then ask() end
    end
    Events.OnTick.Add(later)
end)
