-- Connects the mod to the game's events.
require "RealisticBlood/RB_Render"
require "RealisticBlood/RB_Save"

local RB = RealisticBlood
local Meter = RB.Meter
local min = math.min

local rainTimer = 0
local warm = false

local function onTick()
    -- not while the first blood is flying
    if warm and #RB.Drops.air() == 0 then warm = RB.Floor.warm() end
    local seconds = min(getGameTime():getMultipliedSecondsSinceLastUpdate(), 5)
    if seconds <= 0 then return end
    Meter.start()
    RB.beginFrame()
    RB.now = RB.now + seconds
    RB.updateVanilla(seconds)
    rainTimer = rainTimer + seconds
    if rainTimer > 2 then
        rainTimer = 0
        RB.raining = getClimateManager():isRaining()
    end
    if RB.raining then RB.addRain(seconds) end
    RB.guard(seconds)
    -- Long frames and fast forward are simulated in slow motion instead of in one huge step.
    local dt = min(seconds, 0.1)
    RB.Wounds.answerHits()
    RB.Wounds.update(dt)
    RB.Effects.update()
    RB.Drops.update()
    RB.Faces.update(dt)
    RB.Floor.update()
    RB.updateObjects(seconds)
    Meter.lap("logic")
end

local function onSwing(player, weapon)
    if instanceof(player, "IsoPlayer") and player:isLocalPlayer() then RB.hideVanilla(6) end
end

local function onTickEvenPaused()
    if isGamePaused() then RB.restoreVanilla() end
end

-- The game saves through this function when the player goes to sleep.
local vanillaSave = save
function save(withCharacter)
    RB.restoreVanilla()
    return vanillaSave(withCharacter)
end

local function reset()
    RB.Save.reset()
    RB.restoreVanilla()
    RB.resetCore()
    RB.Wounds.reset()
    RB.resetObjects()
    RB.Faces.reset()
    RB.Drops.reset()
    RB.Effects.reset()
    RB.Store.reset()
    RB.Pools.reset()
    RB.Render.reset()
    RB.Floor.reset()
    Meter.reset()
end

Events.OnTick.Add(onTick)
Events.OnTickEvenPaused.Add(onTickEvenPaused)
Events.OnWeaponSwing.Add(onSwing)
Events.OnWeaponHitCharacter.Add(function(attacker, target, weapon)
    RB.quietWeapon(weapon)
    RB.Wounds.onHit(attacker, target, weapon)
end)
Events.OnThrowableExplode.Add(function(trap, square) RB.Wounds.onExplosion(trap, square) end)
Events.OnZombieDead.Add(function(zombie) RB.Wounds.onDeath(zombie) end)
Events.OnDeadBodySpawn.Add(function(body) RB.Corpses.onBody(body) end)
Events.LoadChunk.Add(function(chunk) RB.Floor.chunkLoaded(chunk) end)
Events.RenderOpaqueObjectsInWorld.Add(function(playerIndex) RB.Render.ground(playerIndex) end)
Events.OnPostRender.Add(function()
    RB.Render.air()
    Meter.frame()
end)
Events.OnPostUIDraw.Add(function() Meter.show() end)
Events.OnPlayerDeath.Add(RB.restoreVanilla)
Events.OnGameStart.Add(function()
    reset()
    RB.Shapes.preload()
    RB.Floor.preload()
    RB.Pools.preload()
    RB.Body.preload()
    RB.Floor.expectLoading()
    warm = true
    RB.recoverVanilla()
    RB.Save.read()
end)
Events.OnSave.Add(function() RB.Save.write() end)
Events.OnMainMenuEnter.Add(reset)
