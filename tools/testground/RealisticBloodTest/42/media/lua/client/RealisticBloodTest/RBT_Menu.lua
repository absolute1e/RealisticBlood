-- The menu (right mouse button or Home), the next plot (End), and the question before anything is built.
require "RealisticBloodTest/RBT_Test"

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
    local text = "Это отдельное тестовое сохранение Realistic Blood.\nПостроить здесь площадку для проверки крови?\nВсё, что стоит на этом поле, будет убрано."
    local dialog = ISModalDialog:new((core:getScreenWidth() - w) / 2, (core:getScreenHeight() - h) / 2, w, h, text, true, nil, function(_, button)
        if button.internal == "YES" then T.build() else T.say("Не строю. Построить можно из меню «Тест крови»") end
    end)
    dialog:initialise()
    dialog:addToUIManager()
end

local function fill(context)
    local menu = sub(context, "Тест крови")
    if not T.isBuilt() then
        menu:addOption("Построить площадку...", nil, ask)
        return
    end
    menu:addOption("Стандартный тест: по зомби на каждом участке", nil, function() T.standard() end)
    menu:addOption("Следующий участок  [End]", nil, function() T.next() end)
    menu:addOption("Убрать всю кровь, трупы и зомби", nil, function()
        T.clear()
        T.say("Чисто")
    end)

    local places = sub(menu, "Перейти на участок")
    for _, p in ipairs(T.plots) do
        places:addOption(p.name, nil, function()
            T.go(p)
            T.log("place " .. p.id)
        end)
    end

    local here = T.nearest()
    local zombies = sub(menu, "Поставить зомби: " .. here.name)
    for _, pose in ipairs(T.POSES) do
        local counts = sub(zombies, pose.name)
        for _, n in ipairs({ 1, 5, 10, 30 }) do counts:addOption(tostring(n), nil, function() T.spawn(here, pose.id, n) end) end
    end

    local weapons = sub(menu, "Оружие и патроны")
    for _, w in ipairs(T.WEAPONS) do weapons:addOption(w.name, nil, function() T.give(w) end) end

    menu:addOption("Поставить новую машину (ключ в кармане)", nil, function() T.say(T.car() and "Машина на асфальте у дороги" or "Машина не встала, подойдите ближе") end)

    local function switch(name, on, set)
        local option = menu:addOption(name, nil, function() set(not on) end)
        menu:setOptionChecked(option, on)
    end
    switch("Бессмертие", T.god == true, T.setGod)
    switch("Зомби нападают", T.attack == true, T.setAttack)
    switch("Ночь", T.night == true, T.setNight)
end

Events.OnFillWorldObjectContextMenu.Add(function(_, context, _, test)
    if test or not T.active() then return end
    fill(context)
end)

Events.OnKeyPressed.Add(function(key)
    if key ~= Keyboard.KEY_HOME and key ~= Keyboard.KEY_END then return end
    if not T.active() or not getPlayer() or not T.isBuilt() then return end
    if key == Keyboard.KEY_END then return T.next() end
    fill(ISContextMenu.get(0, getMouseX(), getMouseY()))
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
    local player = getPlayer()
    player:setUnlimitedAmmo(true)
    player:setUnlimitedEndurance(true)
    local fine, err = pcall(train, player)
    if not fine then T.log("skills: " .. tostring(err)) end
    T.log(string.format("test ground %s | mode %s | blood mod %s | built %s", T.VERSION, T.mode(), T.bloodVersion(), T.isBuilt() and "yes" or "no"))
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
