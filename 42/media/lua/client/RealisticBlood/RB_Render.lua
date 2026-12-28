-- Draws the blood: puddles and marks under bodies and characters, flying blood in front of everything.
require "RealisticBlood/RB_Wounds"

local RB = RealisticBlood
local Shapes, Pools, Store, Floor, Meter, Faces = RB.Shapes, RB.Pools, RB.Store, RB.Floor, RB.Meter, RB.Faces
local sheets = Shapes.sheets
local Render = {}
RB.Render = Render

local floor, abs, sqrt, min, max, atan2, cos, sin, exp =
    math.floor, math.abs, math.sqrt, math.min, math.max, math.atan2, math.cos, math.sin, math.exp

-- Tints of what is in the air. The pictures are grey: dark where blood is thick, light at thin edges. Marks: see RB.colours.
local AIR = { 0.32, 0.016, 0.016 }
local MIST = { 0.40, 0.018, 0.018 }       -- the red of the mist itself
local THROUGH = { 0.74, 0.05, 0.06 }      -- how much of the light of the ground comes through it

-- Sets plain textured drawing with normal transparency and leaves the depth buffer untouched.
local function begin()
    renderIsoCircle(0, 0, 0, 0, 0, 1, 1, 1, 1, 1)
    getRenderer():glDepthMask(false)
end

local function finish() getRenderer():glDepthMask(true) end

-- How an image gets its depth and its shape.
-- The depth of the world is only worked out by the game for sprites, and only for some kinds of objects. An image
-- drawn for no object gets a depth counted from its own map chunk and so ends up in front of everything. Bits of
-- flesh are drawn with the right depth, so one such object, taken out of the world at once, stands in for all blood.
-- A sprite, on the other hand, can be neither turned nor cut. So for each quad a sprite is drawn that is wholly
-- transparent: the game works out its depth, skips the drawing, and the quad that comes next takes this depth.
-- The graphics card takes one depth for each call, so every quad is a call of its own. They must not be joined: when the
-- buffer of the game fills up in the middle of such a row, the rest of it would get a depth behind everything.
-- So the one thing that counts is to draw few of them.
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
-- Blood that lies still on the floor is a part of the floor and is not drawn here at all (RB_Floor). What remains:
--   live: what spreads, runs or grows; its list is made for each frame;
--   sets: what cannot become a part of the floor, on walls and furniture, on stairs and in snow. The images are kept in lists, one set for
--   each map chunk, and put together anew when blood was added or has dried a step further, at most one chunk in a frame.

-- Order of drawing. Small marks have layers of their own: they are left out when the camera is far away.
local FACE, FACE_SMALL, FLOOR, FLOOR_SMALL, POOL_DRY, POOL_WET, POOL_TOP, OVER, GRASS, TRAIL = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10
local LAYERS = 10
local SMALL = { [FLOOR_SMALL] = true, [OVER] = true }      -- not those on walls: there nothing covers up for them
local FAR_ZOOM = 1.6
local SECTION = { [FLOOR_SMALL] = "marks", [POOL_TOP] = "puddles", [GRASS] = "marks", [TRAIL] = "marks" }   -- for the counter: what ends with a layer

local REST = 0.4          -- seconds between two makings of the same chunk's lists
local LIGHT_EVERY = 0.5
local NEVER = 99999999

local target = nil        -- the set of lists that is being filled
local tints = {}          -- its tiles, to follow their light

local function newSet()
    local set = { tiles = {}, seen = {}, n = 0, built = 0, at = -100, lightAt = 0, nextAt = 0, level = 0 }
    for i = 1, LAYERS do set[i] = { n = 0 } end
    return set
end

local live = newSet()
local views = {}

local function noteTile(set, tile, light)
    if tints[tile] then return end
    tints[tile] = true
    local n = set.n + 1
    set.n = n
    set.tiles[n], set.seen[n] = tile, light.seen
end

-- The wall blood hangs on may not be there: the game cuts walls away so that the player can be seen, and only on the level of the player; a
-- door is open, a wall was torn down, a window is broken. This is asked for each frame, or the blood would hang in the air for a while.
-- hole: it is on the glass of a window.
local frameNow, levelNow, playerNow = 0, 0, 0

local function wallGone(tile, axis, hole)
    if tile.wallsAt ~= frameNow then
        tile.wallsAt = frameNow
        local square = tile.square
        tile.cut = square and tile.z == levelNow and square:getPlayerCutawayFlag(playerNow, getTimestampMs()) or 0      -- 1 = north, 2 = west, 3 = both
        for side = 1, 2 do tile[side] = 0 end
    end
    if tile.cut == 3 or tile.cut == (axis == 1 and 2 or 1) then return true end
    if tile[axis] == 0 then tile[axis] = RB.edgeNow(tile, axis) or false end
    local edge = tile[axis]
    return not edge or hole and edge.hole == "open"
end

-- True if a floor above lies over this tile in the picture: one level up is three tiles down the screen.
local function covered(tile, level)
    for k = 1, level - tile.z do
        if RB.tile(tile.x + 3 * k, tile.y + 3 * k, tile.z + k).solid then return true end
    end
    return false
end

-- While blood on a wall is added: its side, and whether it is on the glass of a window. See wallGone.
local side, glass = nil, false

-- Adds the pieces of a mark with one frame of a sheet. cell: number of the frame's cell in the sheet.
local function put(layer, sheet, cell, pieces, r, g, b, a, player)
    local texture = Shapes.texture(sheet)
    if not texture then
        target.nextAt = 0      -- still loading
        return
    end
    if a < 0.004 then return end
    local list = target[layer]
    local across, du, dv = sheet.across, sheet.du, sheet.dv
    local u, v = (cell % across) * du, floor(cell / across) * dv
    local n = list.n
    for i = 1, #pieces do
        local p = pieces[i]
        local light = RB.light(p.tile, player)
        if target ~= live then noteTile(target, p.tile, light) end
        if light.seen and (p.tile.z >= target.level or not covered(p.tile, target.level)) then
            n = n + 1
            local e = list[n]
            if not e then
                e = {}
                list[n] = e
            end
            e.t, e.p, e.light, e.side, e.glass = texture, p, light, side, glass
            e.r0, e.g0, e.b0, e.a = r, g, b, a
            if layer >= FLOOR then e.r, e.g, e.b = r * light.fr, g * light.fg, b * light.fb else e.r, e.g, e.b = r * light.r, g * light.g, b * light.b end
            e.u1, e.v1, e.u2, e.v2 = u + p.u1 * du, v + p.v1 * dv, u + p.u2 * du, v + p.v2 * dv
            e.u3, e.v3, e.u4, e.v4 = u + p.u3 * du, v + p.v3 * dv, u + p.u4 * du, v + p.v4 * dv
        end
    end
    list.n = n
end

-- Adds the pieces of a mark over tufts of grass. The pictures have the colours of blood and are multiplied by their strength already.
local function addOverGrass(m, frame, a)
    local list, light = target[GRASS], RB.light(m.tile, target.player)
    if target ~= live then noteTile(target, m.tile, light) end
    local texture = Floor.sheet(m.sheet)
    if not texture or not light.seen or m.tile.z < target.level and covered(m.tile, target.level) then return end
    local n = list.n
    local shift = frame * (m.w + 1) / 2048
    for i = 1, #m.onGrass do
        local p = m.onGrass[i]
        n = n + 1
        local e = list[n]
        if not e then
            e = {}
            list[n] = e
        end
        e.t, e.p, e.light = texture, p, light
        e.r0, e.g0, e.b0, e.a = a, a, a, a
        e.r, e.g, e.b = a * light.fr, a * light.fg, a * light.fb
        e.u1, e.v1, e.u2, e.v2 = p.u1 + shift, p.v1, p.u2 + shift, p.v2
        e.u3, e.v3, e.u4, e.v4 = p.u3 + shift, p.v3, p.u4 + shift, p.v4
    end
    list.n = n
end

-- A run: its trail, and while it is on its way the drop in front, one pixel of the picture on one of the map. The pictures are multiplied by their strength.
local HEAD_W, HEAD_H = 13, 30

local function addPart(m, part, x, y, w, h, u, v, uw, vh, a, light)
    local texture = Shapes.texture(sheets.trail)
    if not texture then
        target.nextAt = 0
        return
    end
    m.pieces = m.pieces or {}
    local p = m.pieces[part]
    if not p then
        p = { tile = m.tile, x = m.x + 0.06, y = m.y + 0.06, z = m.z }      -- in front of its upper end, the nearest point
        m.pieces[part] = p
    end
    p.x1, p.y1, p.x2, p.y2, p.x3, p.y3, p.x4, p.y4 = x, y, x + w, y, x + w, y + h, x, y + h
    local list = target[TRAIL]
    local n = list.n + 1
    list.n = n
    local e = list[n]
    if not e then
        e = {}
        list[n] = e
    end
    e.t, e.p, e.light, e.side, e.glass = texture, p, light, side, glass
    e.r0, e.g0, e.b0, e.a = a, a, a, a
    e.r, e.g, e.b = a * light.fr, a * light.fg, a * light.fb
    e.u1, e.v1, e.u2, e.v2 = u / 1024, v / 256, (u + uw) / 1024, v / 256
    e.u3, e.v3, e.u4, e.v4 = e.u2, (v + vh) / 256, e.u1, (v + vh) / 256
end

local function putTrail(m, pi)
    local tile = m.tile
    if tile.z < target.level and covered(tile, target.level) then return end
    local light = RB.wallLight(tile, m.axis, pi)
    local left, top, whole = Faces.place(m)
    local w = Floor.TRAIL_W
    if not m.run then
        local part = 0
        return Floor.layers(m, function(_, frame, a)
            part = part + 1
            local u, v = Floor.trail(m.look, frame, whole)
            addPart(m, part, left, top, w, whole, u, v, w, whole, a, light)
        end)
    end
    local a = (1 - RB.washed(m, tile)) * m.alpha
    if a < 0.01 then return end
    local length = min(whole, m.len * 192)
    if length > 1 then
        -- the lower end of the picture is the foot of the wall: it is uncovered from above
        local u, v = Floor.trail(m.look, 0, whole)
        addPart(m, 1, left, top, w, length, u, v, w, length, a, light)
    end
    -- The drop gathers first. It pulls a tail that gets as thin as the trail; the tail does not reach over the place where it began.
    local size = m.wait1 > 0 and max(0.35, min(1, 1 - m.wait0 / m.wait1)) or 1
    local down = min(top + whole + 1, top + length + 4)
    local high = min(HEAD_H, down - top + 1) / HEAD_H
    local cx = left + w / 2
    addPart(m, 2, cx - HEAD_W * size / 2, down - HEAD_H * high * size, HEAD_W * size, HEAD_H * high * size, m.look * (HEAD_W + 1), Floor.TRAIL_H + 2 + HEAD_H * (1 - high),
        HEAD_W, HEAD_H * high, a, light)
end

-- Whether a point can be on the screen at the present zoom. The camera may be some tiles off the player.
local halfWide, halfHigh, zoomNow = 30, 30, 1

local function measureScreen(pi)
    zoomNow = getCore():getZoom(pi)
    halfWide = getCore():getScreenWidth() * zoomNow / 128 + 12
    halfHigh = getCore():getScreenHeight() * zoomNow / 64 + 16
end

local function near(x, y, px, py)
    local dx, dy = x - px, y - py
    return abs(dx - dy) < halfWide and abs(dx + dy) < halfHigh
end

local function drawAll(list)
    local count = list.n
    if count == 0 then return end
    local north, renderer = IsoDirections.N, getRenderer()
    local sx, sy = shiftX, shiftY
    local right, low = getCore():getScreenWidth() * zoomNow + 40, getCore():getScreenHeight() * zoomNow + 40
    local drawn = 0
    for i = 1, count do
        local e = list[i]
        local p = e.p
        local x1, y1, x3, y3 = p.x1 + sx, p.y1 + sy, p.x3 + sx, p.y3 + sy
        if not (e.side and wallGone(p.tile, e.side, e.glass)) and (x1 > -40 or x3 > -40) and (x1 < right or x3 < right) and (y1 > -40 or y3 > -40) and (y1 < low or y3 < low) then
            drawn = drawn + 1
            anchor:render(carrier, p.x, p.y, p.z, north, 0, 0, clear, false)
            renderer:renderPoly(e.t, x1, y1, p.x2 + sx, p.y2 + sy, x3, y3, p.x4 + sx, p.y4 + sy,
                e.r, e.g, e.b, e.a, e.u1, e.v1, e.u2, e.v2, e.u3, e.v3, e.u4, e.v4)
        end
    end
    Meter.quads = Meter.quads + drawn
end

-- The pictures of the layers GRASS and TRAIL are multiplied by their strength already.
local function drawList(list, layer)
    if layer ~= GRASS and layer ~= TRAIL or list.n == 0 then return drawAll(list) end
    getRenderer():glBlendFunc(1, 771)
    drawAll(list)
    getRenderer():glBlendFunc(770, 771)
end

-- One layer of a mark at a frame between two: the next frame in full, and this one fading out over it. What
-- both have stays as it is, and only what the threshold has just passed goes. Of small marks just the nearest
-- frame is drawn: from one to the next only a few pixels change.
-- Of the time between two frames the first part shows just one of them, that saves a third of the drawing.
local HOLD = 0.55
local function mix(part) return max(0, (part - HOLD) / (1 - HOLD)) end

local function putFrame(layer, sheet, shape, frame, last, pieces, tint, a, player, small)
    if small then frame = floor(frame + 0.5) end
    local k = floor(frame)
    local part = frame - k
    if target ~= live then part = mix(part) end
    if part > 0.03 then
        if k + 1 < last then put(layer, sheet, shape + (k + 1) * sheet.count, pieces, tint[1], tint[2], tint[3], a, player) end
        put(layer, sheet, shape + k * sheet.count, pieces, tint[1], tint[2], tint[3], a * (1 - part), player)
    elseif k < last then
        put(layer, sheet, shape + k * sheet.count, pieces, tint[1], tint[2], tint[3], a, player)
    end
end

-- The lists of this chunk have to be made again in so many seconds.
local function again(seconds)
    local at = RB.now + max(2.5, seconds)
    if at < target.nextAt then target.nextAt = at end
end

local LAST = RB.LAST

local function planNext(m, stage)
    if RB.raining and m.tile.outside then again(4) end
    if stage.fresh then again(m.dry * RB.drySpeed() / (m.small and 15 or 30))
    elseif m.small and not RB.keepsSmall() then again(stage.eaten > 0 and m.fade * RB.fadeSpeed() / 15 or RB.fadesIn(m)) end
end

---------------------------------------------------------------- marks on the floor

local function putCloud(m, pi)
    -- blood spreading in water: a pinkish cloud that soon thins out
    local t = (RB.now - m.born) / m.life
    if t >= 1 or t < 0 then return end
    local r = m.size * (0.16 + 0.5 * sqrt(t))
    local z = m.tile.z
    if not m.pieces then m.pieces = { { tile = m.tile, z = z, u1 = 0, v1 = 0, u2 = 1, v2 = 0, u3 = 1, v3 = 1, u4 = 0, v4 = 1 } } end
    local p = m.pieces[1]
    local cx, cy = (m.x - m.y) * 64, (m.x + m.y) * 32 - z * 192
    local w, h = r * 64, r * 32
    p.x, p.y = m.x + r / 2, m.y + r / 2
    p.x1, p.y1, p.x2, p.y2, p.x3, p.y3, p.x4, p.y4 = cx - w, cy - h, cx + w, cy - h, cx + w, cy + h, cx - w, cy + h
    put(FLOOR, sheets.mist, m.look + floor(4 + 11 * t) * sheets.mist.count, m.pieces, 0.5, 0.13, 0.13, (1 - t) * 0.75, pi)
end

local function putFloor(m, pi)
    if m.life then return putCloud(m, pi) end
    local stage = RB.stage(m)
    if stage == false then Store.remove(m) end
    if not stage then return end
    local pieces = RB.Drops.pieces(m)
    if not pieces then return end
    local wash = RB.washed(m, m.tile)
    if wash >= 1 then return Store.remove(m) end
    local mat = m.height and RB.MATERIALS.Wood or m.tile.mat
    local alpha = (1 - wash) * (mat.look == "smooth" and 0.95 or 0.4 + 0.45 * mat.marks)
    if target ~= live then planNext(m, stage) end
    if m.kind == "flesh" then
        local k = stage.dry * (stage.fresh and stage.fresh / LAST or 1)
        local meat, dried = RB.COLOURS.all.meat, RB.COLOURS.all.meatdry
        put(FLOOR_SMALL, sheets.flesh, m.look, pieces, meat[1] + (dried[1] - meat[1]) * k, meat[2] + (dried[2] - meat[2]) * k,
            meat[3] + (dried[3] - meat[3]) * k, 1 - wash, pi)
        return
    end
    local colours = RB.colours(mat)
    local sheet, look = sheets[m.kind], m.look
    local layer = m.over and OVER or m.small and FLOOR_SMALL or FLOOR
    if stage.dry > 0 then
        if m.small then putFrame(layer, sheet, look, stage.eaten, LAST, pieces, colours.drysmall, alpha * stage.dry * 0.92, pi, true)
        elseif not stage.fresh or stage.fresh > 0.6 then
            local tint = colours.dry
            put(layer, sheet, look + LAST * sheet.count, pieces, tint[1], tint[2], tint[3], alpha * stage.dry, pi)
        end
    end
    -- the last frames are all but empty
    if stage.fresh and (stage.fresh < 13 or stage.dry == 0) then putFrame(layer, sheet, look, stage.fresh, LAST, pieces, colours.wet, alpha, pi, m.kind ~= "wall" and stage.dry > 0) end
end

---------------------------------------------------------------- walls and sides of things

local function drawFace(m, pi)
    local stage = RB.stage(m)
    if stage == false then Store.remove(m) end
    if not stage then return end
    local pieces = RB.Faces.pieces(m)
    local wash = RB.washed(m, m.tile)
    if wash >= 1 then return Store.remove(m) end
    if target ~= live then planNext(m, stage) end
    local alpha = (1 - wash) * m.alpha * 0.96
    local colours = RB.COLOURS.hard
    local sheet, look = sheets[m.kind], m.look
    local layer = m.small and FACE_SMALL or FACE
    if stage.dry > 0 then
        if m.small then putFrame(layer, sheet, look, stage.eaten, LAST, pieces, colours.drysmall, alpha * stage.dry * 0.92, pi, true)
        else put(layer, sheet, look + LAST * sheet.count, pieces, colours.dry[1], colours.dry[2], colours.dry[3], alpha * stage.dry, pi) end
    end
    -- it dries in steps, like the blood on the floor: one picture at a time, the next after some ten seconds
    if stage.fresh then putFrame(layer, sheet, look, stage.fresh, LAST, pieces, colours.wet, alpha, pi, target ~= live or m.small and stage.dry > 0) end
end

local function putFace(m, pi)
    if m.kind == "run" and m.len < 0.01 then return end
    local light = RB.light(m.tile, pi)
    if target ~= live then noteTile(target, m.tile, light) end
    if not light.seen then return end
    side = m.wall and m.axis or nil
    if m.wall and not m.glassAt then
        local edge = RB.edgeNow(m.tile, m.axis)
        m.glassAt = edge and RB.inHole(edge, m.axis == 1 and m.y - m.tile.y or m.x - m.tile.x, m.z - m.tile.z) and "glass" or "wall"
    end
    glass = m.glassAt == "glass"
    if m.kind == "trail" then
        local left = putTrail(m, pi)
        side, glass = nil, false
        if left == false then return Store.remove(m) end
        local stage = target ~= live and RB.stage(m)
        if stage then planNext(m, stage) end
        return
    end
    drawFace(m, pi)
    side, glass = nil, false
end

local function putMark(m, pi)
    if m.onGrass then
        target.player = pi
        local left = Floor.layers(m, addOverGrass)
        if left == false then return Store.remove(m) end
        if target ~= live and left then
            local stage = RB.stage(m)
            if stage then planNext(m, stage) end
        end
        return
    end
    if m.axis then putFace(m, pi) else putFloor(m, pi) end
end

---------------------------------------------------------------- puddles
-- First the dry layers of all puddles, then the wet ones, then the thick middles of those that touch another:
-- so the edge of one never shows inside the other, and they look like one puddle.

local function putPool(p, pi)
    local stage = Pools.stage(p)
    if not stage then return end
    local pieces = Pools.pieces(p)
    if not pieces then return end
    local wash = RB.washed(p, p.tile)
    if wash >= 1 then return Store.remove(p) end
    local alpha = 1 - wash
    local sheet, k = Pools.sheet(p)
    local first = k * Pools.FRAMES
    if target ~= live then
        if RB.raining and p.tile.outside then again(4) end
        if stage.wet > 0 then again(p.dry * RB.drySpeed() / 40) end
    end
    local colours = RB.colours(p.mat)
    if stage.dry > 0.1 then
        local tint = colours.dry
        put(POOL_DRY, sheet, first + Pools.DRY, pieces, tint[1], tint[2], tint[3], alpha * stage.dry, pi)
    end
    if stage.wet <= 0 then return end
    local tint = colours.wet
    local r, g, b = tint[1], tint[2], tint[3]
    if stage.aged > 0 then
        local dried, k = colours.dry, stage.aged
        r, g, b = r + (dried[1] - r) * k, g + (dried[2] - g) * k, b + (dried[3] - b) * k
    end
    local frame = floor(stage.frame)
    local part = stage.frame - frame
    local a = alpha * stage.wet
    if stage.growing then
        -- the frame before stays in full, the new ground comes in over it
        put(POOL_WET, sheet, first + frame, pieces, r, g, b, a, pi)
        if part > 0.03 then put(POOL_WET, sheet, first + frame + 1, pieces, r, g, b, a * part, pi) end
    else
        part = mix(part)
        if part > 0.03 then
            if frame + 1 < Pools.DRY then put(POOL_WET, sheet, first + frame + 1, pieces, r, g, b, a, pi) end
            a = a * (1 - part)
        end
        if frame < Pools.DRY then put(POOL_WET, sheet, first + frame, pieces, r, g, b, a, pi) end
        if p.touching and stage.frame < 22 and not Floor.takes(p) then
            put(POOL_TOP, sheet, first + max(16, frame + 1), pieces, r * 0.9, g, b, alpha, pi)
        end
    end
    local gloss = stage.gloss * p.mat.gloss
    if gloss > 0.02 and p.kind == "pool" and stage.frame > 9 then
        local shine = RB.COLOURS.all.shine
        put(POOL_TOP, sheet, first + Pools.GLOSS, pieces, shine[1], shine[2], shine[3], 0.16 * gloss * min(1, (stage.frame - 9) / 5) * alpha, pi)
    end
end

---------------------------------------------------------------- one chunk

local function make(c, set, pi, level)
    target, set.level = set, level
    set.built, set.at, set.nextAt = c.version, RB.now, NEVER
    set.lightAt = RB.now + LIGHT_EVERY * RB.rnd(0.8, 1.2)
    for i = 1, LAYERS do set[i].n = 0 end
    for tile in pairs(tints) do tints[tile] = nil end
    set.n = 0
    Store.tidy(c)
    for i = 1, #c.marks do
        local m = c.marks[i]
        if not m.isLive and not m.gone and (m.onGrass or not Floor.takes(m)) then putMark(m, pi) end
    end
    for i = 1, #c.pools do
        local p = c.pools[i]
        if not p.isLive and not p.gone and not Floor.takes(p) then putPool(p, pi) end
    end
    if c.version ~= set.built then
        -- some of it was gone for good
        Store.tidy(c)
        set.built = c.version
    end
end

-- The light of the tiles changes all the time.
local function relight(c, set, pi)
    set.lightAt = RB.now + LIGHT_EVERY * RB.rnd(0.8, 1.2)
    for i = 1, set.n do
        local light = RB.light(set.tiles[i], pi)
        if light.seen ~= set.seen[i] then
            set.nextAt = 0
            return
        end
    end
    for i = 1, LAYERS do
        local list = set[i]
        for k = 1, list.n do
            local e = list[k]
            local light = e.light
            if i >= FLOOR then e.r, e.g, e.b = e.r0 * light.fr, e.g0 * light.fg, e.b0 * light.fb else e.r, e.g, e.b = e.r0 * light.r, e.g0 * light.g, e.b0 * light.b end
        end
    end
end

---------------------------------------------------------------- what is on the screen

local LEVELS_BELOW = 2

local function findChunks(view, px, py, pz)
    view.at, view.px, view.py, view.pz = RB.now, px, py, pz
    local n = 0
    local reach = (halfWide + halfHigh) / 2
    local cx0, cx1, cy0, cy1 = floor((px - reach) / 8), floor((px + reach) / 8), floor((py - reach) / 8), floor((py + reach) / 8)
    for z = pz - LEVELS_BELOW, pz do
        for cy = cy0, cy1 do
            for cx = cx0, cx1 do
                local c = Store.chunk(cx, cy, z)
                -- 8 tiles across: its middle may be up to 4 tiles off in both directions
                if c then
                    local dx, dy = cx * 8 + 4 - px, cy * 8 + 4 - py
                    if abs(dx - dy) < halfWide + 8 and abs(dx + dy) < halfHigh + 8 then
                        n = n + 1
                        view.chunks[n] = c
                    end
                end
            end
        end
    end
    for i = #view.chunks, n + 1, -1 do view.chunks[i] = nil end
end

-- Seconds of play from which a mark no longer changes with every frame.
local function restsAt(m)
    if m.isPool then return Pools.rests(m) end
    return max(m.madeAt, m.born + m.appear)
end

local function makeLive(view, pi)
    target, live.level = live, view.pz
    for i = 1, LAYERS do live[i].n = 0 end
    local list = Store.live()
    local laying = 6        -- marks to be laid on the map in this frame at most: it is the costly part
    local n, count = 0, #list
    for i = 1, count do
        local m = list[i]
        local c = m.chunk
        local onScreen = c.z <= view.pz and near(m.x, m.y, view.px, view.py)
        local keep = not m.gone
        if keep and m.life then
            if RB.now - m.born >= m.life then
                Store.remove(m)
                keep = false
            end
        elseif keep and m.onGrass then
            local set = c.views[pi]
            if not onScreen or (set and set.built >= m.version) then keep = false end
        elseif keep and not m.run and restsAt(m) <= RB.now then
            if m.isLive then
                m.isLive = false
                if Floor.takes(m) then Floor.add(m) end
                Store.changed(c)
                m.version = c.version
            end
            -- it is drawn from here until the floor or the lists of its chunk have taken it over
            if Floor.takes(m) then
                if Floor.shows(m) or not onScreen then keep = false end
            else
                local set = c.views[pi]
                if not onScreen or (set and set.built >= m.version) then keep = false end
            end
        end
        if keep then
            n = n + 1
            list[n] = m
            if onScreen and RB.now >= m.born and (m.pieces or m.onGrass or m.kind == "run" or m.kind == "trail" or laying > 0) then
                if not m.pieces and not m.onGrass and m.kind ~= "trail" then laying = laying - 1 end
                if m.isPool then putPool(m, pi) else putMark(m, pi) end
            end
        end
    end
    for i = count, n + 1, -1 do list[i] = nil end
end

function Render.visible() return views[0] and #views[0].chunks or 0 end

function Render.ground(pi)
    Meter.start()
    if Store.count(true) + Store.count(false) > 0 then
        local player = getSpecificPlayer(pi)
        if player then Render.lying(pi, player:getX(), player:getY(), floor(player:getZ() + 0.01)) end
    end
end

function Render.lying(pi, px, py, pz)
    prepare()
    frameNow, levelNow, playerNow = frameNow + 1, pz, pi
    local view = views[pi]
    if not view then
        view = { chunks = {}, at = -100, px = 0, py = 0, pz = 0, turn = 0 }
        views[pi] = view
    end
    measureScreen(pi)
    if RB.now - view.at > 0.25 or view.at > RB.now or view.pz ~= pz or abs(px - view.px) + abs(py - view.py) > 2 then findChunks(view, px, py, pz) end
    -- one chunk gets new lists, one its light
    local chunks = view.chunks
    local count = #chunks
    local made, lit, dried = 0, 0, false
    for i = 1, count do
        view.turn = view.turn % count + 1
        local c = chunks[view.turn]
        local set = c.views[pi]
        if not set then
            set = newSet()
            c.views[pi] = set
        end
        c.seenAt = RB.now
        if not dried and Floor.dry(c) then dried = true end
        local first = set.at < 0
        if made < (first and 3 or 1) and (first or RB.now >= set.nextAt or set.level ~= pz or (set.built ~= c.version and RB.now - set.at >= REST)) then
            made = made + 1
            make(c, set, pi, pz)
        elseif lit < 1 and RB.now >= set.lightAt then
            lit = lit + 1
            relight(c, set, pi)
            Floor.check(c)
        end
    end
    makeLive(view, pi)
    measureCamera(pi)
    Meter.lap("lists")
    begin()
    local far = zoomNow > FAR_ZOOM
    for layer = 1, LAYERS do
        if not (far and SMALL[layer]) then
            for i = 1, count do
                local set = chunks[i].views[pi]
                if set then drawList(set[layer], layer) end
            end
        end
        if SECTION[layer] then Meter.lap(SECTION[layer]) end
    end
    for layer = 1, LAYERS do
        if not (far and SMALL[layer]) then drawList(live[layer], layer) end
        if SECTION[layer] then Meter.lap(SECTION[layer]) end
    end
    finish()
    Meter.lap("marks")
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
    Meter.quads = Meter.quads + 1
    getRenderer():renderPoly(texture, cx - ax - bx, cy - ay - by, cx + ax - bx, cy + ay - by, cx + ax + bx, cy + ay + by, cx - ax + bx, cy - ay + by,
        r, g, b, a, u0, v0, u1, v0, u1, v1, u0, v1)
end

local function drawPuff(p, pi)
    local age = RB.now - p.born
    local t = age / p.life
    if t < 0 or t >= 1 then return end
    local light = RB.light(p.home, pi)
    if not light.seen then return end
    local grow = min(1, t / 0.36)
    grow = grow * (2 - grow)
    local half = p.size / 2 * (0.5 + 0.5 * grow + 0.14 * t)
    -- it drifts, slower and slower
    local way = (1 - exp(-3.2 * age)) / 3.2
    local x, y, z = p.x + p.vx * way, p.y + p.vy * way, p.z - 0.02 * age * age
    local cx, cy = (x - y) * 64, (x + y) * 32 - z * 192
    -- the first frames are nearly empty; start where the cloud can be seen
    local frame = 1.4 + 13.6 * t
    local k = floor(frame)
    local part = frame - k
    local sheet, angle = sheets.haze, p.angle + p.turn * t
    -- A colour laid half through over the ground mixes with it: red over yellow boards is orange, over white tiles pink. So it works like
    -- real mist: it swallows the green and the blue of the ground behind it, whatever that is (the ground times the picture), and
    -- adds a little red of its own, or nothing would be seen over a dark floor.
    local thick = p.thick * min(1, 0.35 + t * 5)
    local renderer = getRenderer()
    renderer:glBlendFunc(774, 771)
    -- of the time between two frames the first and the last part show just one of them: a third less to draw
    local next = k < 15 and max(0, min(1, (part - 0.25) / 0.5)) or 0
    for i = next < 1 and 0 or 1, next > 0 and 1 or 0 do
        local a = min(1, thick * 1.1) * (i == 0 and 1 - next or next)
        drawTurned(sheet, p.look + (k + i) * sheet.count, x, y, z, cx, cy, half, half, angle, p.flip, THROUGH[1] * a, THROUGH[2] * a, THROUGH[3] * a, a, 0.06)
    end
    renderer:glBlendFunc(1, 771)
    local a = thick * 0.4
    drawTurned(sheet, p.look + min(15, floor(frame + 0.5)) * sheet.count, x, y, z, cx, cy, half, half, angle, p.flip, MIST[1] * light.r * a, MIST[2] * light.g * a,
        MIST[3] * light.b * a, a, 0.06)
    renderer:glBlendFunc(770, 771)
end

local FALL = RB.Path.FALL
local SLOWING = 4                    -- how fast blood in the air loses speed
local FAR_AT = 1 / (1 - exp(-SLOWING * 0.4))
local TEARING = 0.15                 -- seconds a neck takes to tear
local LEFT = 0.26                    -- length of a drop, as a part of the string it came from

local function smooth(x)
    x = max(0, min(1, x))
    return x * x * (3 - 2 * x)
end

-- Where the parts of a string are now, from its tip to the wound; places on the map in pixels. The first index is 0.
local X, Y, NX, NY, TORN, TORN_AT, DOWN = {}, {}, {}, {}, {}, {}, {}     -- TORN_AT: seconds since it is torn

-- Way of a part of a string that left the wound `age` seconds ago: along its direction and down, in pixels.
local function flown(reach, age, t)
    if age <= 0 then return 0, 0 end
    local drop = FALL * age * age * 192
    if t.low then drop = min(drop, max(0, t.z - t.home.z) * 192) end
    return reach * (1 - exp(-SLOWING * age)) * FAR_AT, drop
end

-- A picture between two points, each with its normal and half width.
local function drawStrip(t, u0, v0, u1, v1, ax, ay, anx, any, aw, bx, by, bnx, bny, bw, down, r, g, b, alpha)
    anchor:render(carrier, t.x + 0.08, t.y + 0.08, t.z - down / 192, IsoDirections.N, 0, 0, clear, false)
    Meter.quads = Meter.quads + 1
    ax, ay, bx, by = ax + shiftX, ay + shiftY, bx + shiftX, by + shiftY
    getRenderer():renderPoly(sheets.strand.texture, ax + anx * aw, ay + any * aw, bx + bnx * bw, by + bny * bw, bx - bnx * bw, by - bny * bw, ax - anx * aw, ay - any * aw,
        r, g, b, alpha, u0, v0, u1, v0, u1, v1, u0, v1)
end

local function drawThread(t, pi)
    local age = RB.now - t.born
    if age <= 0 or age >= t.life then return end
    local light = RB.light(t.home, pi)
    if not light.seen or not Shapes.texture(sheets.strand) then return end
    local r, g, b = AIR[1] * light.r * t.dark, AIR[2] * light.g, AIR[3] * light.b
    local x0, y0 = (t.x - t.y) * 64, (t.x + t.y) * 32 - t.z * 192
    local sheet = sheets.strand
    local u, v = (t.look % sheet.across) * sheet.du, floor(t.look / sheet.across) * sheet.dv
    -- thin blood must not get lost between the pixels when the camera is far away
    local seen = max(1, zoomNow * 0.8)
    if not t.long then
        local far, down = flown(t.reach, age, t)
        -- it draws together to a drop while it flies
        local near, down2 = flown(t.reach * 0.92, age - t.flow * (1 - 0.6 * smooth((age - 0.1) / 0.3)), t)
        local hx, hy, bx, by = x0 + t.c * far, y0 + t.s * far + down, x0 + t.c * near, y0 + t.s * near + down2
        local dx, dy = hx - bx, hy - by
        local length = sqrt(dx * dx + dy * dy)
        -- It points the way it flies. Its own two ends do not tell: at the top of an arc they are in the same place.
        local speed = t.reach * SLOWING * exp(-SLOWING * age) * FAR_AT
        dx, dy = t.c * speed, t.s * speed + (t.low and 0 or 2 * FALL * age * 192)
        local fast = max(0.1, sqrt(dx * dx + dy * dy))
        dx, dy = dx / fast, dy / fast
        local gone = smooth((t.life - age) / 0.12)
        local size = min(gone, 0.4 + age / 0.05)
        if size <= 0 then return end
        length = length * gone
        bx, by = hx - dx * length, hy - dy * length
        -- it is never shorter than a drop, and the picture has an empty border
        local more = (max(0, 3.2 - length / 2) + 1) * gone
        local w = t.wide * 0.8 * size * seen * t.flip
        drawStrip(t, u, v, u + sheet.du, v + sheet.dv, bx - dx * more, by - dy * more, -dy, dx, w, hx + dx * more, hy + dy * more, -dy, dx, w, down, r, g, b, 1)
        return
    end
    local n, nodes = t.n, t.nodes
    for i = 0, n do
        local node = nodes[i]
        local far, down = flown(node.reach, age - node.at, t)
        X[i], Y[i], DOWN[i] = x0 + node.c * far, y0 + node.s * far + down, down
        TORN_AT[i] = i == n and age - t.flow - 0.1 or age - node.tear - TEARING
        -- its end leaves the wound at last, and then it is thin there too
        TORN[i] = i == n and smooth((age - t.flow) / 0.1) or i == 0 and 0.55 + 0.45 * smooth((age - node.tear) / TEARING) or smooth((age - node.tear) / TEARING)
    end
    for i = 0, n do
        local p, q = max(0, i - 1), min(n, i + 1)
        local dx, dy = X[p] - X[q], Y[p] - Y[q]
        local length = sqrt(dx * dx + dy * dy)
        if length > 0.05 then dx, dy = dx / length, dy / length else dx, dy = nodes[i].c, nodes[i].s end
        NX[i], NY[i] = -dy, dx
    end
    -- of the strip only the middle is used, its ends are soft
    local u0, u1, v1 = u + sheet.du * 0.35, u + sheet.du * 0.65, v + sheet.dv
    for i = 1, n - 1, 2 do
        local bead = nodes[i]
        local size = smooth((t.fall - (age - bead.at)) / 0.14) * seen
        if size > 0 and age > nodes[i - 1].at then
            local w = bead.wide * 0.8 * size * (1 + 0.25 * min(TORN[i - 1], TORN[i + 1]))
            local free = TORN[i - 1] >= 1 and TORN[i + 1] >= 1
            if free then
                -- a drop of its own: one picture, with soft ends
                local ax, ay = X[i] + (X[i - 1] - X[i]) * LEFT, Y[i] + (Y[i - 1] - Y[i]) * LEFT
                local bx, by = X[i] + (X[i + 1] - X[i]) * LEFT, Y[i] + (Y[i + 1] - Y[i]) * LEFT
                local dx, dy = ax - bx, ay - by
                local length = max(0.1, sqrt(dx * dx + dy * dy))
                dx, dy = dx / length, dy / length
                -- it gets round in a moment
                local since = min(TORN_AT[i - 1], TORN_AT[i + 1])
                local round = smooth(since / 0.12)
                local more = max(0, w * 1.1 - length / 2) * round
                local half = w * (0.62 + 0.1 * round)
                drawStrip(t, u + 2 * sheet.du, v, u + 3 * sheet.du, v1, ax + dx * more, ay + dy * more, -dy, dx, half, bx - dx * more, by - dy * more, -dy, dx, half, DOWN[i], r, g, b, 1)
            end
            for k = i - 1, free and -1 or i + 1, 2 do
                -- a torn neck draws back into its bead
                local q = TORN[k]
                local back = (1 - LEFT) * smooth(((k == 0 and max(0, (q - 0.55) / 0.45) or q) - 0.25) / 0.75)
                local ex, ey = X[k] + (X[i] - X[k]) * back, Y[k] + (Y[i] - Y[k]) * back
                if abs(ex - X[i]) + abs(ey - Y[i]) > 0.1 then
                    drawStrip(t, u0, v, u1, v1, ex, ey, NX[k], NY[k], nodes[k].wide * 0.8 * (1 - q) * (1 - q) * size, X[i], Y[i], NX[i], NY[i], w, DOWN[i], r, g, b, 1)
                end
            end
        end
    end
end

local function drawDrop(d, pi)
    local t = RB.now - d.born
    if d.traced and t >= d.hit.t then return end
    -- in the first moments the drops of a burst are still part of the strings: they come out of them
    local grown = d.role == "drip" and 1 or smooth((t - 0.015) / 0.08)
    if grown < 0.05 then return end
    local light = RB.light(d.home, pi)
    if not light.seen then return end
    local x, y, z = d.x + d.vx * t, d.y + d.vy * t, d.z + d.vz * t - FALL * t * t
    local cx, cy = (x - y) * 64, (x + y) * 32 - z * 192
    if d.kind == "flesh" then
        drawTurned(sheets.flesh, d.look, x, y, z, cx, cy, 3.6 * d.size * grown, 3.6 * d.size * grown, d.look + t * 5, 1, 0.5 * light.r, 0.09 * light.g, 0.08 * light.b, 1, 0.05)
        return
    end
    local sx = (d.vx - d.vy) * 64
    local sy = (d.vx + d.vy) * 32 - (d.vz - 2 * FALL * t) * 192
    local half = d.size * (2.6 + min(3.2, sqrt(sx * sx + sy * sy) / 90))
    drawTurned(sheets.bits, d.look, x, y, z, cx, cy, half * 1.25 * grown, d.size * 2.7 * grown, atan2(sy, sx), d.look % 2 == 0 and 1 or -1,
        AIR[1] * light.r, AIR[2] * light.g, AIR[3] * light.b, 0.95, 0.05)
end

function Render.air()
    Meter.start()
    local air = RB.Drops.air()
    local count = #air
    local player = count > 0 and getPlayer()
    if player then
        prepare()
        local pi, px, py, pz = player:getPlayerNum(), player:getX(), player:getY(), floor(player:getZ() + 0.01)
        measureScreen(pi)
        measureCamera(pi)
        begin()
        local far = zoomNow > FAR_ZOOM
        -- mist first, then the threads and drops in front of it
        for pass = 1, 2 do
            for i = 1, count do
                local p = air[i]
                if (p.kind == "puff") == (pass == 1) and p.z < pz + 1 and near(p.x, p.y, px, py) then
                    if p.kind == "puff" then drawPuff(p, pi)
                    elseif p.kind == "thread" then
                        if p.long or not far then drawThread(p, pi) end
                    elseif not far or p.kind == "flesh" then drawDrop(p, pi) end
                end
            end
        end
        finish()
    end
    Meter.lap("particles")
    if Meter.on then Render.hits() end
end

-- With the debug option: where the last hits started (circle), which way the blood went (line of dots), and how far.
function Render.hits()
    local list = RB.Effects.shown
    for i = 1, #list do
        local h = list[i]
        if h.note then
            -- where a puddle begins, and where a body came to rest
            if RB.now - h.at < 6 then renderIsoCircle(h.x, h.y, h.z, 0.09, 12, 2, 1, 0, 1, 1) end
        elseif RB.now - h.at < 4 then
            renderIsoCircle(h.x, h.y, h.z, 0.06, 12, 2, 1, 1, 0, 1)
            local down = sqrt(max(0.04, h.z - h.floor) / FALL)
            for k = 1, 8 do
                local t = down * k / 8
                local far = h.reach * k / 8
                renderIsoCircle(h.x + h.dx * far, h.y + h.dy * far, h.z - FALL * t * t, 0.02, 6, 2, 0, 1, 1, 1)
            end
            renderIsoCircle(h.x + h.dx * h.reach, h.y + h.dy * h.reach, h.floor, 0.12, 14, 2, 0, 1, 0, 1)
            local near = h.low and 0.1 or 0.55
            renderIsoCircle(h.x + h.dx * near, h.y + h.dy * near, h.floor, 0.12, 14, 2, 0, 1, 0, 1)
        end
    end
end

function Render.reset()
    views, carrier = {}, nil
    live = newSet()
end
