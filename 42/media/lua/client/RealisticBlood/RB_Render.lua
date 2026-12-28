-- Draws the live blood: puddles and marks under bodies and characters, flying blood in front of everything.
require "RealisticBlood/RB_Wounds"
require "RealisticBlood/RB_Bodies"

local RB = RealisticBlood
local Shapes, Pools, Bodies = RB.Shapes, RB.Pools, RB.Bodies
local sheets = Shapes.sheets
local Render = {}
RB.Render = Render

local floor, abs, sqrt, min, max, atan2, cos, sin = math.floor, math.abs, math.sqrt, math.min, math.max, math.atan2, math.cos, math.sin

-- Tints. The pictures are grey: dark where blood is thick, light at thin edges.
local FRESH = { 0.37, 0.016, 0.016 }
local DRIED = { 0.19, 0.075, 0.052 }
local DRIED_SMALL = { 0.24, 0.09, 0.062 }
local AIR = { 0.32, 0.016, 0.016 }
local MIST = { 0.42, 0.05, 0.048 }

-- Sets plain textured drawing with normal transparency and leaves the depth buffer untouched.
local function begin()
    renderIsoCircle(0, 0, 0, 0, 0, 1, 1, 1, 1, 1)
    getRenderer():glDepthMask(false)
end

local function finish() getRenderer():glDepthMask(true) end

-- The game compares the depth of an image with the world only for some kinds of objects. An image drawn
-- for no object, as this mod did before, gets a depth counted from its own map chunk instead of the
-- camera and so ends up in front of everything: walls, roofs, bodies, the player. Bits of flesh are
-- drawn with the right depth, so one such object, taken out of the world at once, stands in for all blood.
local carrier = nil

local function makeCarrier()
    carrier = IsoZombieGiblets.new(getCell())
    carrier:removeFromWorld()
    carrier:removeFromSquare()
end

-- How an image gets its depth and its shape.
-- The depth of the world is only worked out by the game for sprites, and only for some kinds of objects. An image
-- drawn for no object gets a depth counted from its own map chunk and so ends up in front of everything. Bits of
-- flesh are drawn with the right depth, so one such object, taken out of the world at once, stands in for all blood.
-- A sprite, on the other hand, can be neither turned nor cut. So for each quad a sprite is drawn that is wholly
-- transparent: the game works out its depth, skips the drawing, and the quad that comes next takes this depth.
local carrier, anchor, clear = nil, nil, nil

local function prepare()
    if carrier then return end
    carrier = IsoZombieGiblets.new(getCell())
    carrier:removeFromWorld()
    carrier:removeFromSquare()
    if not anchor then
        local sprite = IsoSprite.CreateSprite(IsoSpriteManager.instance)
        sprite:LoadSingleTexture(sheets.bits.file)
        anchor = IsoSpriteInstance.new(sprite)
        clear = ColorInfo.new(1, 1, 1, 0)
    end
end

-- What to add to a point of the world map in pixels to get its place in the picture of a player. A point
-- close to the corner of the screen is used, so that no digits get lost in large numbers.
local shiftX, shiftY = 0, 0

local function measureCamera(pi)
    local zoom = getCore():getZoom(pi)
    local cx, cy = getCameraOffX() / 64, getCameraOffY() / 32
    local x, y = floor((cx + cy) / 2), floor((cy - cx) / 2)
    shiftX = (isoToScreenX(pi, x, y, 0) - getPlayerScreenLeft(pi)) * zoom - (x - y) * 64
    shiftY = (isoToScreenY(pi, x, y, 0) - getPlayerScreenTop(pi)) * zoom - (x + y) * 32
end

---------------------------------------------------------------- lists
-- What lies on the floor changes slowly, so the list of quads is rebuilt only once in a while and just
-- replayed on every frame. The work of a rebuild is spread evenly over many frames, or each one would be felt as a
-- jerk. What is still spreading or growing is drawn from a second list, made anew for each frame. One pair per player.

local REBUILD_BUSY, REBUILD_QUIET = 0.25, 0.8   -- seconds from one rebuild to the next
local FRAMES_BUSY, FRAMES_QUIET = 8, 24         -- frames over which one is spread
local MIN_ITEMS = 24                            -- fewest items looked at in a frame
local lists = {}

-- Adds the pieces of a mark with one frame of a sheet. cell: number of the frame's cell in the sheet.
local function put(list, sheet, cell, pieces, r, g, b, a, player)
    local texture = Shapes.texture(sheet)
    if not texture or a < 0.004 then return end
    local across, du, dv = sheet.across, sheet.du, sheet.dv
    local u, v = (cell % across) * du, floor(cell / across) * dv
    local n = list.n
    for i = 1, #pieces do
        local p = pieces[i]
        local light = RB.light(p.tile, player)
        if light.seen then
            n = n + 1
            local e = list[n]
            if not e then
                e = {}
                list[n] = e
            end
            e.t, e.p = texture, p
            e.r, e.g, e.b, e.a = r * light.r, g * light.g, b * light.b, a
            e.u1, e.v1, e.u2, e.v2 = u + p.u1 * du, v + p.v1 * dv, u + p.u2 * du, v + p.v2 * dv
            e.u3, e.v3, e.u4, e.v4 = u + p.u3 * du, v + p.v3 * dv, u + p.u4 * du, v + p.v4 * dv
        end
    end
    list.n = n
end

local function drawList(list)
    local north, renderer = IsoDirections.N, getRenderer()
    local sx, sy = shiftX, shiftY
    for i = 1, list.n do
        local e = list[i]
        local p = e.p
        anchor:render(carrier, p.x, p.y, p.z, north, 0, 0, clear, false)
        renderer:renderPoly(e.t, p.x1 + sx, p.y1 + sy, p.x2 + sx, p.y2 + sy, p.x3 + sx, p.y3 + sy, p.x4 + sx, p.y4 + sy,
            e.r, e.g, e.b, e.a, e.u1, e.v1, e.u2, e.v2, e.u3, e.v3, e.u4, e.v4)
    end
end

-- Whether a point can be on the screen at the present zoom. The camera may be some tiles off the player.
local halfWide, halfHigh = 30, 30

local function measureScreen(pi)
    local zoom = getCore():getZoom(pi)
    halfWide = getCore():getScreenWidth() * zoom / 128 + 12
    halfHigh = getCore():getScreenHeight() * zoom / 64 + 16
end

local function near(x, y, px, py)
    local dx, dy = x - px, y - py
    return abs(dx - dy) < halfWide and abs(dx + dy) < halfHigh
end

-- One layer of a mark at a frame between two: the next frame in full, and this one fading out over it. What
-- both have stays as it is, and only what the threshold has just passed goes. Of small marks just the nearest
-- frame is drawn: from one to the next only a few pixels change, and there are hundreds of these marks.
local function putFrame(list, sheet, shape, frame, last, pieces, tint, a, player, small)
    if small then frame = floor(frame + 0.5) end
    local k = floor(frame)
    local part = frame - k
    if part > 0.03 then
        if k + 1 < last then put(list, sheet, shape + (k + 1) * sheet.across, pieces, tint[1], tint[2], tint[3], a, player) end
        put(list, sheet, shape + k * sheet.across, pieces, tint[1], tint[2], tint[3], a * (1 - part), player)
    elseif k < last then
        put(list, sheet, shape + k * sheet.across, pieces, tint[1], tint[2], tint[3], a, player)
    end
end

---------------------------------------------------------------- marks on the floor

local LAST = RB.LAST

local function listSpot(list, s, view)
    if s.tile.z > view.pz or not near(s.x, s.y, view.px, view.py) then return end
    local pi = view.player
    if s.life then
        -- blood spreading in water: a pinkish cloud that soon thins out
        local t = (RB.now - s.born) / s.life
        if t >= 1 or t < 0 then return end
        local r = s.size * (0.16 + 0.5 * sqrt(t))
        local z = s.tile.z
        local mist = sheets.mist
        if not s.pieces then s.pieces = { { tile = s.tile, z = z, u1 = 0, v1 = 0, u2 = 1, v2 = 0, u3 = 1, v3 = 1, u4 = 0, v4 = 1 } } end
        local p = s.pieces[1]
        local cx, cy = (s.x - s.y) * 64, (s.x + s.y) * 32 - z * 192
        local w, h = r * 64, r * 32
        p.x, p.y = s.x + r / 2, s.y + r / 2
        p.x1, p.y1, p.x2, p.y2, p.x3, p.y3, p.x4, p.y4 = cx - w, cy - h, cx + w, cy - h, cx + w, cy + h, cx - w, cy + h
        put(list, mist, s.look + floor(4 + 11 * t) * mist.across, s.pieces, 0.5, 0.13, 0.13, (1 - t) * 0.75, pi)
        return
    end
    local stage = RB.stage(s)
    if not stage then return end
    local pieces = RB.Drops.pieces(s)
    if not pieces then return end
    Bodies.mark(list.zone, s.tile)
    local mat = s.height and RB.MATERIALS.Wood or s.tile.mat
    local alpha = (1 - s.wash) * (mat.look == "smooth" and 0.95 or 0.4 + 0.45 * mat.marks)
    if s.kind == "flesh" then
        local k = stage.dry * (stage.fresh and stage.fresh / LAST or 1)
        put(list, sheets.flesh, s.look, pieces, 0.5 - 0.22 * k, 0.1, 0.09 - 0.02 * k, 1 - s.wash, pi)
        return
    end
    local sheet, look = sheets[s.kind], s.look
    if stage.dry > 0 then
        if s.kind == "wall" then
            put(list, sheet, look + LAST * sheet.across, pieces, DRIED[1], DRIED[2], DRIED[3], alpha * stage.dry, pi)
        else
            local tint = mat.dry or DRIED_SMALL
            putFrame(list, sheet, look, stage.eaten, LAST, pieces, tint, alpha * stage.dry * 0.92, pi, true)
        end
    end
    if stage.fresh then putFrame(list, sheet, look, stage.fresh, LAST, pieces, mat.fresh or FRESH, alpha, pi, s.fade and stage.dry > 0) end
end

---------------------------------------------------------------- walls and sides of things

local function listFace(list, m, view)
    if m.cancelled or floor(m.bottom + 0.01) > view.pz or not near(m.x, m.y, view.px, view.py) then return end
    if m.kind == "run" and m.len < 0.01 then return end
    local light = RB.light(m.tile, view.player)
    if not light.seen then return end
    -- The wall itself is hidden so that the player can be seen: hide its blood as well.
    if m.wall and (light.hidden == 3 or light.hidden == (m.axis == 1 and 2 or 1)) then return end
    local stage = RB.stage(m)
    if not stage then return end
    local pieces = RB.Faces.pieces(m)
    Bodies.mark(list.zone, m.tile)
    local alpha = (1 - m.wash) * m.alpha * 0.96
    local sheet, look, pi = sheets[m.kind], m.look, view.player
    if stage.dry > 0 then
        if m.fade then
            putFrame(list, sheet, look, stage.eaten, LAST, pieces, DRIED_SMALL, alpha * stage.dry * 0.92, pi, true)
        else
            put(list, sheet, look + LAST * sheet.across, pieces, DRIED[1], DRIED[2], DRIED[3], alpha * stage.dry, pi)
        end
    end
    if stage.fresh then putFrame(list, sheet, look, stage.fresh, LAST, pieces, FRESH, alpha, pi, m.fade and stage.dry > 0) end
end

---------------------------------------------------------------- puddles
-- First the dry layers of all puddles, then the wet ones, then the thick middles of those that touch another:
-- so the edge of one never shows inside the other, and they look like one puddle.

local function eachPool(add)
    return function(list, p, view)
        if p.z > view.pz or not near(p.midX, p.midY, view.px, view.py) then return end
        local stage = Pools.stage(p)
        if not stage then return end
        local pieces = Pools.pieces(p)
        if not pieces then return end
        local sheet, k = Pools.sheet(p)
        add(list, p, stage, sheet, k * Pools.FRAMES, pieces, 1 - p.wash, view)
    end
end

local poolBase = eachPool(function(list, p, stage, sheet, first, pieces, alpha, view)
    for i = 1, #pieces do Bodies.mark(list.zone, pieces[i].tile) end
    if stage.dry <= 0 then return end
    local tint = p.mat.dry or DRIED
    put(list, sheet, first + Pools.DRY, pieces, tint[1], tint[2], tint[3], alpha * stage.dry, view.player)
end)

local poolWet = eachPool(function(list, p, stage, sheet, first, pieces, alpha, view)
    if stage.wet <= 0 then return end
    local tint = p.mat.fresh or FRESH
    local k = floor(stage.frame)
    local part = stage.frame - k
    local a = alpha * stage.wet
    if stage.growing then
        -- the frame before stays in full, the new ground comes in over it
        put(list, sheet, first + k, pieces, tint[1], tint[2], tint[3], a, view.player)
        if part > 0.03 then put(list, sheet, first + k + 1, pieces, tint[1], tint[2], tint[3], a * part, view.player) end
    else
        if part > 0.03 then
            if k + 1 < Pools.DRY then put(list, sheet, first + k + 1, pieces, tint[1], tint[2], tint[3], a, view.player) end
            a = a * (1 - part)
        end
        if k < Pools.DRY then put(list, sheet, first + k, pieces, tint[1], tint[2], tint[3], a, view.player) end
    end
end)

local poolTop = eachPool(function(list, p, stage, sheet, first, pieces, alpha, view)
    if stage.wet <= 0 then return end
    if not stage.growing and Pools.touches(p) and stage.frame < 26 then
        local tint = p.mat.fresh or FRESH
        put(list, sheet, first + max(16, floor(stage.frame) + 1), pieces, tint[1] * 0.9, tint[2], tint[3], alpha, view.player)
    end
    local gloss = stage.gloss * p.mat.gloss
    if gloss > 0.02 and p.kind == "pool" and stage.frame > 9 then
        -- the wet shine comes and goes a little as the camera moves past
        local k = 0.6 + 0.4 * RB.noise(p.midX * 2 - view.px * 1.3, p.midY * 2 - view.py * 1.3)
        put(list, sheet, first + Pools.GLOSS, pieces, 0.62, 0.42, 0.42, 0.2 * k * gloss * min(1, (stage.frame - 9) / 5) * alpha, view.player)
    end
end)

---------------------------------------------------------------- putting the lists together

-- A mark is part of a rebuilt list only if it had come to rest when the rebuild began. Until the next one it is
-- drawn from the live list. Time a mark rests from:
local function restsAt(m) return max(m.added, m.born + m.appear) end

local function resting(add)
    return function(list, m, view)
        if not m.run and not m.life and restsAt(m) <= view.at then add(list, m, view) end
    end
end

local restingSpot = resting(listSpot)

local function restingPool(add)
    return function(list, p, view)
        if Pools.rests(p) <= view.at then add(list, p, view) end
    end
end

local function facesOf() return RB.Faces.marks() end
local function spotsOf() return RB.Drops.spots() end

-- Every layer goes through all its items before the next one starts.
local LAYERS = {
    { items = facesOf, add = resting(listFace) },
    { items = spotsOf, add = function(list, s, view) if not s.over then restingSpot(list, s, view) end end },
    { items = Pools.list, add = restingPool(poolBase) },
    { items = Pools.list, add = restingPool(poolWet) },
    { items = Pools.list, add = restingPool(poolTop) },
    { items = spotsOf, add = function(list, s, view) if s.over then restingSpot(list, s, view) end end },
}

-- zone: where the blood of the list is, to find the bodies that lie in it
local function newList() return { n = 0, zone = Bodies.newZone() } end

local function startBuild(view)
    local all = #RB.Faces.marks() + #RB.Drops.spots() * 2 + #Pools.list() * 3
    view.portion = max(MIN_ITEMS, math.ceil(all / (view.busy and FRAMES_BUSY or FRAMES_QUIET)))
    view.at, view.removed = RB.now, RB.removed
    view.layer, view.next = 1, 1
    view.back.n = 0
    Bodies.clear(view.back.zone)
    measureScreen(view.player)
end

local function build(view)
    -- Something was removed and the lists moved up: items would be skipped, so start again.
    if view.removed ~= RB.removed then startBuild(view) end
    local left, back = view.portion, view.back
    while left > 0 do
        local layer = LAYERS[view.layer]
        local items, add = layer.items(), layer.add
        local last = min(#items, view.next + left - 1)
        for i = view.next, last do add(back, items[i], view) end
        left = left - max(1, last - view.next + 1)
        if last < #items then
            view.next = last + 1
        else
            view.layer, view.next = view.layer + 1, 1
            if view.layer > #LAYERS then
                view.front, view.back = back, view.front
                view.frontAt, view.layer = view.at, 0
                return
            end
        end
    end
end

local function listLive(view)
    local live, since = view.live, view.frontAt
    live.n = 0
    -- one common zone, or a body near both kinds of marks would be drawn once too often
    live.zone = view.front.zone
    local count = 0
    local marks = RB.Faces.marks()
    for i = 1, #marks do
        local m = marks[i]
        if m.run or restsAt(m) > since then
            listFace(live, m, view)
            count = count + 1
        end
    end
    local spots = RB.Drops.spots()
    for i = 1, #spots do
        local s = spots[i]
        if s.life or restsAt(s) > since then
            listSpot(live, s, view)
            count = count + 1
        end
    end
    local pools = Pools.list()
    local growing = false
    for i = 1, #pools do
        if Pools.rests(pools[i]) > since then
            growing = true
            poolBase(live, pools[i], view)
            poolWet(live, pools[i], view)
        end
    end
    if growing then
        for i = 1, #pools do
            if Pools.rests(pools[i]) > since then poolTop(live, pools[i], view) end
        end
    end
    -- many marks in the live list: take them over soon
    view.busy = count > 12
end

local function groundLists(pi, player)
    local view = lists[pi]
    if not view then
        view = { player = pi, front = newList(), back = newList(), live = { n = 0 }, layer = 0, at = -100, frontAt = -1 }
        lists[pi] = view
        measureScreen(pi)
    end
    view.px, view.py, view.pz = player:getX(), player:getY(), floor(player:getZ() + 0.01)
    if view.layer == 0 then
        local wait = view.busy and REBUILD_BUSY or REBUILD_QUIET
        if RB.now - view.at >= wait or view.at > RB.now or view.removed ~= RB.removed then startBuild(view) end
    end
    if view.layer > 0 then build(view) end
    listLive(view)
    return view
end

function Render.ground(playerIndex)
    if #Pools.list() == 0 and #RB.Drops.spots() == 0 and #RB.Faces.marks() == 0 then return end
    local player = getSpecificPlayer(playerIndex)
    if not player then return end
    prepare()
    local view = groundLists(playerIndex, player)
    if view.front.n + view.live.n == 0 then return end
    measureCamera(playerIndex)
    begin()
    drawList(view.front)
    drawList(view.live)
    finish()
    Bodies.draw(view.front.zone, playerIndex, floor(player:getZ()), near, view.px, view.py)
end

-- A body has just become a picture on the floor.
function Render.bodySpawned(body)
    for _, view in pairs(lists) do
        Bodies.spawned(view.front.zone, body)
        Bodies.spawned(view.back.zone, body)
    end
end

---------------------------------------------------------------- air

-- A picture facing the camera, turned by an angle. (cx, cy): its middle in pixels of the world map.
local function drawTurned(sheet, cell, x, y, z, cx, cy, halfW, halfH, angle, flip, r, g, b, a, lift)
    local texture = Shapes.texture(sheet)
    if not texture or a < 0.004 then return end
    local across, du, dv = sheet.across, sheet.du, sheet.dv
    local u0, v0 = (cell % across) * du, floor(cell / across) * dv
    local u1, v1 = u0 + du, v0 + dv
    local c, s = cos(angle), sin(angle)
    local ax, ay = c * halfW, s * halfW
    local bx, by = -s * halfH * flip, c * halfH * flip
    cx, cy = cx + shiftX, cy + shiftY
    anchor:render(carrier, x + lift, y + lift, z, IsoDirections.N, 0, 0, clear, false)
    getRenderer():renderPoly(texture, cx - ax - bx, cy - ay - by, cx + ax - bx, cy + ay - by, cx + ax + bx, cy + ay + by, cx - ax + bx, cy - ay + by,
        r, g, b, a, u0, v0, u1, v0, u1, v1, u0, v1)
end

local function drawPuff(p, pi)
    local t = (RB.now - p.born) / p.life
    if t < 0 or t >= 1 then return end
    local light = RB.light(p.tile, pi)
    if not light.seen then return end
    local grow = min(1, t / 0.36)
    grow = grow * (2 - grow)
    local half = p.size / 2 * (0.5 + 0.5 * grow + 0.14 * t)
    local cx, cy = (p.x - p.y) * 64, (p.x + p.y) * 32 - p.z * 192
    -- the first frames are nearly empty; start where the cloud can be seen
    local frame = 1.4 + 13.6 * t
    local k = floor(frame)
    local part = frame - k
    local sheet, angle = sheets.mist, p.angle + p.turn * t
    local r, g, b = MIST[1] * light.r, MIST[2] * light.g, MIST[3] * light.b
    drawTurned(sheet, p.look + k * sheet.across, p.x, p.y, p.z, cx, cy, half, half, angle, p.flip, r, g, b, p.thick * (1 - part), 0.06)
    if k < 15 then drawTurned(sheet, p.look + (k + 1) * sheet.across, p.x, p.y, p.z, cx, cy, half, half, angle, p.flip, r, g, b, p.thick * part, 0.06) end
end

local STRETCHED, TORN = 0.24, 0.36   -- seconds until a thread is at its full length and until it tears

local function drawThread(t, pi)
    local age = RB.now - t.born
    if age < 0 or age >= t.life then return end
    local light = RB.light(t.tile, pi)
    if not light.seen then return end
    local frame
    if age < STRETCHED then
        local left = 1 - age / STRETCHED
        frame = 5.9 * (1 - left * left)
    elseif age < TORN then frame = 6
    else frame = 6 + 9.9 * (age - TORN) / (t.life - TORN) end
    local fall = max(0, age - 0.24)
    local drop = 2.4 * fall * fall * 192
    -- it moves on a little and sags as it falls
    local angle = t.angle
    local c, s = cos(angle), sin(angle)
    if c >= 0 then angle = angle + fall * 0.7 else angle = angle - fall * 0.7 end
    local half = t.length / 2
    local out = half + t.push * min(1, age / 0.3) * (1 + fall * 2)
    local sheet = t.sheet
    local cx, cy = (t.x - t.y) * 64 + c * out, (t.x + t.y) * 32 - t.z * 192 + s * out + drop
    drawTurned(sheet, t.look + floor(frame) * sheet.across, t.x, t.y, t.z - drop / 192, cx, cy, half * 1.08, (t.long and half * 0.54 or half * 0.56) * t.wide, angle, t.flip,
        AIR[1] * light.r * t.dark, AIR[2] * light.g, AIR[3] * light.b, 1, 0.08)
end

local function drawDrop(d, pi)
    -- In the first moments it is still part of the threads.
    if d.role and d.age < 0.1 then return end
    local light = RB.light(d.tile, pi)
    if not light.seen then return end
    local cx, cy = (d.x - d.y) * 64, (d.x + d.y) * 32 - d.z * 192
    if d.flesh then
        drawTurned(sheets.flesh, d.look, d.x, d.y, d.z, cx, cy, 3.6 * d.size, 3.6 * d.size, d.look + d.age * 5, 1, 0.5 * light.r, 0.09 * light.g, 0.08 * light.b, 1, 0.05)
        return
    end
    local sx = (d.vx - d.vy) * 64
    local sy = (d.vx + d.vy) * 32 - d.vz * 192
    local half = d.size * (2.6 + min(3.2, sqrt(sx * sx + sy * sy) / 90))
    drawTurned(sheets.bits, d.look, d.x, d.y, d.z, cx, cy, half * 1.25, d.size * 2.7, atan2(sy, sx), d.look % 2 == 0 and 1 or -1,
        AIR[1] * light.r, AIR[2] * light.g, AIR[3] * light.b, 0.95, 0.05)
end

function Render.air()
    local air, puffs, threads = RB.Drops.air(), RB.Effects.puffs(), RB.Effects.threads()
    if #air + #puffs + #threads == 0 then return end
    local player = getPlayer()
    if not player then return end
    prepare()
    local pi, px, py, pz = player:getPlayerNum(), player:getX(), player:getY(), floor(player:getZ() + 0.01)
    measureCamera(pi)
    begin()
    for i = 1, #puffs do
        local p = puffs[i]
        if p.z < pz + 1 and near(p.x, p.y, px, py) then drawPuff(p, pi) end
    end
    for i = 1, #threads do
        local t = threads[i]
        if t.z < pz + 1 and near(t.x, t.y, px, py) then drawThread(t, pi) end
    end
    for i = 1, #air do
        local d = air[i]
        if d.z < pz + 1 and near(d.x, d.y, px, py) then drawDrop(d, pi) end
    end
    finish()
end

function Render.reset() lists, carrier = {}, nil end
