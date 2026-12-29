-- Draws the blood: puddles and marks under bodies and characters, flying blood in front of everything.
require "RealisticBlood/RB_Wounds"
require "RealisticBlood/RB_Cover"

local RB = RealisticBlood
local Shapes, Pools, Store, Floor, Meter, Faces, Cover = RB.Shapes, RB.Pools, RB.Store, RB.Floor, RB.Meter, RB.Faces, RB.Cover
local sheets = Shapes.sheets
local Render = {}
RB.Render = Render

local floor, abs, sqrt, min, max, atan2, cos, sin, exp =
    math.floor, math.abs, math.sqrt, math.min, math.max, math.atan2, math.cos, math.sin, math.exp

-- Tints of what is in the air. The pictures are grey: dark where blood is thick, light at thin edges. Marks: see RB.colours.
local AIR = { 0.32, 0.016, 0.016 }
local MIST = { 0.42, 0.05, 0.048 }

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
local FACE, FACE_SMALL, FLOOR, FLOOR_SMALL, POOL_DRY, POOL_WET, POOL_TOP, OVER, GRASS = 1, 2, 3, 4, 5, 6, 7, 8, 9
local LAYERS = 9
local SMALL = { [FLOOR_SMALL] = true, [OVER] = true }      -- not those on walls: there nothing covers up for them
local FAR_ZOOM = 1.6
local SECTION = { [FLOOR_SMALL] = "marks", [POOL_TOP] = "puddles", [GRASS] = "marks" }   -- for the counter: what ends with a layer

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

local function wallGone(tile, axis, hole, p)
    if tile.wallsAt ~= frameNow then
        tile.wallsAt = frameNow
        local square = tile.square
        tile.cut = square and tile.z == levelNow and square:getPlayerCutawayFlag(playerNow, getTimestampMs()) or 0      -- 1 = north, 2 = west, 3 = both
        for side = 1, 2 do tile[side] = 0 end
    end
    if tile.cut == 3 or tile.cut == (axis == 1 and 2 or 1) then return true end
    if tile[axis] == 0 then tile[axis] = RB.edgeNow(tile, axis) or false end
    local edge = tile[axis]
    if not edge or hole and edge.hole == "open" then return true end
    if p and p.hole ~= edge.hole and p.mark and p.mark.wall and not p.mark.gone then
        -- the window was broken or opened, or has got a new pane: the blood is laid on it anew
        local m = p.mark
        m.pieces = nil
        for _, set in pairs(m.chunk.views) do set.nextAt = 0 end
        return true
    end
    return false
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

-- True if the parts of a mark on neighbouring tiles of a wall can be drawn as one picture.
local ALIKE = 0.08
local function fits(pieces, player, level)
    local tiles = pieces.tiles
    local a = RB.light(tiles[1], player)
    for i = 1, #tiles do
        local b = RB.light(tiles[i], player)
        if not b.seen or abs(a.r - b.r) + abs(a.g - b.g) + abs(a.b - b.b) > ALIKE or tiles[i].z < level and covered(tiles[i], level) then return false end
    end
    return true
end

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
    local parts = nil
    if side and pieces.whole and fits(pieces, player, target.level) then
        parts, pieces = pieces, pieces.whole
        if target ~= live then
            for i = 1, #parts.tiles do noteTile(target, parts.tiles[i], RB.light(parts.tiles[i], player)) end
        end
    end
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
            e.t, e.p, e.light, e.side, e.glass, e.late = texture, p, light, side and (p.axis or side), glass, p.late
            e.parts, e.first, e.u, e.v, e.du, e.dv = parts, i == 1, u, v, du, dv
            e.r0, e.g0, e.b0, e.a = r, g, b, a
            if p.late then target.late = true end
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

-- late: only what belongs to windows, otherwise all but that.
local function drawAll(list, late)
    local count = list.n
    if count == 0 then return end
    local north, renderer = IsoDirections.N, getRenderer()
    local sx, sy = shiftX, shiftY
    local right, low = getCore():getScreenWidth() * zoomNow + 40, getCore():getScreenHeight() * zoomNow + 40
    local drawn = 0
    for i = 1, count do
        local e = list[i]
        local p = e.p
        local parts, gone = e.parts, 0
        if parts then
            for k = 1, #parts.tiles do
                if wallGone(parts.tiles[k], e.side, e.glass, p) then gone = gone + 1 end
            end
            if gone > 0 and gone < #parts.tiles and e.first then
                -- a part of the wall is cut away: tile by tile
                for k = 1, #parts do
                    local q = parts[k]
                    if not wallGone(q.tile, e.side, e.glass, q) then
                        drawn = drawn + 1
                        anchor:render(carrier, q.x, q.y, q.z, north, 0, 0, clear, false)
                        renderer:renderPoly(e.t, q.x1 + sx, q.y1 + sy, q.x2 + sx, q.y2 + sy, q.x3 + sx, q.y3 + sy, q.x4 + sx, q.y4 + sy, e.r, e.g, e.b, e.a,
                            e.u + q.u1 * e.du, e.v + q.v1 * e.dv, e.u + q.u2 * e.du, e.v + q.v2 * e.dv, e.u + q.u3 * e.du, e.v + q.v3 * e.dv, e.u + q.u4 * e.du, e.v + q.v4 * e.dv)
                    end
                end
            end
        end
        local x1, y1, x3, y3 = p.x1 + sx, p.y1 + sy, p.x3 + sx, p.y3 + sy
        if (e.late == true) == (late == true) and gone == 0 and not (e.side and not parts and wallGone(p.tile, e.side, e.glass, p)) and (x1 > -40 or x3 > -40) and (x1 < right or x3 < right) and (y1 > -40 or y3 > -40) and (y1 < low or y3 < low) then
            drawn = drawn + 1
            anchor:render(carrier, p.x, p.y, p.z, north, 0, 0, clear, false)
            renderer:renderPoly(e.t, x1, y1, p.x2 + sx, p.y2 + sy, x3, y3, p.x4 + sx, p.y4 + sy,
                e.r, e.g, e.b, e.a, e.u1, e.v1, e.u2, e.v2, e.u3, e.v3, e.u4, e.v4)
        end
    end
    Meter.quads = Meter.quads + drawn
end

-- The pictures of the layer GRASS are multiplied by their strength already.
local function drawList(list, layer, late)
    if layer ~= GRASS or list.n == 0 then return drawAll(list, late) end
    getRenderer():glBlendFunc(1, 771)
    drawAll(list, late)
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
    elseif m.small and not m.kept and not RB.keepsSmall() then again(stage.eaten > 0 and m.fade * RB.fadeSpeed() / 15 or RB.fadesIn(m)) end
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

local BOTH = { wall = { sheets.wall_in, sheets.wall_out }, spot = { sheets.spot_in, sheets.spot_out }, speck = { sheets.speck_in, sheets.speck_out }, run = { sheets.tall, sheets.run_out } }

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
    -- the fresh and the dry layer in one picture, with the strength it has inside or outside
    local both = BOTH[m.kind]
    both = both and both[m.alpha < 1 and 2 or 1]
    if both and stage.fresh and (m.kind ~= "run" or stage.dry >= 1) then
        local frame = floor(stage.fresh + 0.5)
        if frame < LAST or not m.small then return put(layer, both, look + frame * both.count, pieces, 1, 1, 1, (1 - wash) * (m.kind == "run" and both == sheets.tall and m.alpha or 1), pi) end
    end
    if stage.dry > 0 then
        if m.small then putFrame(layer, sheet, look, stage.eaten, LAST, pieces, colours.drysmall, alpha * stage.dry * 0.92, pi, true)
        else put(layer, sheet, look + LAST * sheet.count, pieces, colours.dry[1], colours.dry[2], colours.dry[3], alpha * stage.dry, pi) end
    end
    -- it dries in steps, like the blood on the floor: one picture at a time, the next after some ten seconds
    if stage.fresh then putFrame(layer, sheet, look, stage.fresh, LAST, pieces, colours.wet, alpha, pi, target ~= live or m.small and stage.dry > 0) end
end

-- A long run: one picture for the fresh and the dry blood together, on one to three pieces.
local function drawLong(m, pi)
    local frame = 0
    if not m.run then
        local stage = RB.stage(m)
        if not stage then return end
        if target ~= live then planNext(m, stage) end
        if not stage.fresh then frame = LAST elseif stage.dry > 0 then frame = max(1, min(LAST - 1, floor(stage.fresh + 0.5))) end
    end
    local wash = RB.washed(m, m.tile)
    if wash >= 1 then return Store.remove(m) end
    put(FACE, sheets.tall, m.look + frame * sheets.tall.count, RB.Faces.pieces(m), 1, 1, 1, (1 - wash) * m.alpha, pi)
end

local function putFace(m, pi)
    if (m.kind == "run" or m.kind == "trail") and m.len < 0.01 then return end
    local light = RB.light(m.tile, pi)
    if target ~= live then noteTile(target, m.tile, light) end
    if not light.seen then return end
    side = m.wall and m.axis or nil
    if m.wall and not m.glassAt then
        local edge = RB.edgeNow(m.tile, m.axis)
        local u, h = m.axis == 1 and m.y - m.tile.y or m.x - m.tile.x, m.z - m.tile.z
        -- a run that comes down over the glass counts as well
        local on = edge and edge.hole and not RB.besideHole(u) and h > RB.HOLE_LOW and ((m.kind == "trail" or m.kind == "run") and not m.hang or h < RB.HOLE_HIGH)
        m.glassAt, m.onWindow = on and "glass" or "wall", edge ~= nil and edge.hole ~= nil
    end
    -- other marks are cut at an empty window by themselves
    glass = m.glassAt == "glass" and (m.kind == "trail" or m.kind == "run")
    if m.kind == "trail" then
        drawLong(m, pi)
        side, glass = nil, false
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

-- kind, mat, sheet and k (the shape in it): its own, or on a rug those of the part that soaks in.
local function putSheet(p, pi, stage, alpha, pieces, kind, mat, sheet, k)
    local first = k * Pools.FRAMES
    local colours = RB.colours(mat)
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
    local gloss = stage.gloss * mat.gloss
    if gloss > 0.02 and kind == "pool" and stage.frame > 9 then
        local shine = RB.COLOURS.all.shine
        put(POOL_TOP, sheet, first + Pools.GLOSS, pieces, shine[1], shine[2], shine[3], 0.16 * gloss * min(1, (stage.frame - 9) / 5) * alpha, pi)
    end
end

local function putPool(p, pi)
    local stage = Pools.stage(p)
    if not stage then return end
    local pieces = Pools.pieces(p)
    if not pieces then return end
    local wash = RB.washed(p, p.tile)
    if wash >= 1 then return Store.remove(p) end
    if target ~= live then
        if RB.raining and p.tile.outside then again(4) end
        if stage.wet > 0 then again(p.dry * RB.drySpeed() / 40) end
    end
    local sheet, k = Pools.sheet(p)
    putSheet(p, pi, stage, 1 - wash, pieces, p.kind, p.mat, sheet, k)
    if p.soaked and #p.soaked > 0 then
        sheet, k = Pools.soakSheet(p)
        putSheet(p, pi, stage, 1 - wash, p.soaked, "soft", RB.MATERIALS.Carpet, sheet, k)
    end
end

---------------------------------------------------------------- one chunk

local function make(c, set, pi, level)
    target, set.level = set, level
    set.built, set.at, set.nextAt = c.version, RB.now, NEVER
    set.lightAt = RB.now + LIGHT_EVERY * RB.rnd(0.8, 1.2)
    for i = 1, LAYERS do set[i].n = 0 end
    set.late = false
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
            if i < FLOOR and e.parts and not fits(e.parts, pi, set.level) then
                set.nextAt = 0
                return
            end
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
    target, live.level, live.late = live, view.pz, false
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
        elseif keep and not m.run and not m.leaving and restsAt(m) <= RB.now then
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

-- What is in the air is worked out first and drawn after that: between the two comes the depth of the things that hide it (RB_Cover).
local flying, flown = {}, 0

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
    Cover.blood(cx, cy, abs(ax) + abs(bx), abs(ay) + abs(by), x + y + 2 * lift)
    cx, cy = cx + shiftX, cy + shiftY
    flown = flown + 1
    local q = flying[flown]
    if not q then
        q = {}
        flying[flown] = q
    end
    q.t, q.x, q.y, q.z, q.r, q.g, q.b, q.a, q.u0, q.v0, q.u1, q.v1 = texture, x + lift, y + lift, z, r, g, b, a, u0, v0, u1, v1
    q.x1, q.y1, q.x2, q.y2 = cx - ax - bx, cy - ay - by, cx + ax - bx, cy + ay - by
    q.x3, q.y3, q.x4, q.y4 = cx + ax + bx, cy + ay + by, cx - ax + bx, cy - ay + by
end

-- For Cover.draw: the colours are locked and only what is there of a picture gives its depth. The glass of windows is half there: blood is seen behind it.
local function lockColours()
    local renderer = getRenderer()
    renderer:glColorMask(0, 0, 0, 0)
    renderer:glEnable(3008)
    renderer:glAlphaFunc(516, 0.65)
end

local function unlockColours()
    local renderer = getRenderer()
    renderer:glDepthMask(false)
    renderer:glAlphaFunc(516, 0)
    renderer:glColorMask(1, 1, 1, 1)
end

local function putDepth(texture, x, y, z, x1, y1, x2, y2, u1, v1, u2, v2)
    x1, y1, x2, y2 = x1 + shiftX, y1 + shiftY, x2 + shiftX, y2 + shiftY
    -- it locks the depth buffer, so that is opened after it
    anchor:render(carrier, x, y, z, IsoDirections.N, 0, 0, clear, false)
    local renderer = getRenderer()
    renderer:glDepthMask(true)
    renderer:renderPoly(texture, x1, y1, x2, y1, x2, y2, x1, y2, 1, 1, 1, 1, u1, v1, u2, v1, u2, v2, u1, v2)
end

-- Draws what was worked out.
local function flush(pi)
    if flown == 0 then return end
    Meter.quads = Meter.quads + Cover.draw(pi, lockColours, putDepth, unlockColours)
    local renderer, north = getRenderer(), IsoDirections.N
    for i = 1, flown do
        local q = flying[i]
        anchor:render(carrier, q.x, q.y, q.z, north, 0, 0, clear, false)
        renderer:renderPoly(q.t, q.x1, q.y1, q.x2, q.y2, q.x3, q.y3, q.x4, q.y4, q.r, q.g, q.b, q.a, q.u0, q.v0, q.u1, q.v0, q.u1, q.v1, q.u0, q.v1)
    end
    Meter.quads = Meter.quads + flown
    flown = 0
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
    local sheet, angle = sheets.mist, p.angle + p.turn * t
    local thick = p.thick * min(1, 0.35 + t * 5)
    -- Half of what is seen is the ground behind it: over yellow boards or green grass the usual red would look orange.
    local mist = p.home.mat.mist or MIST
    local r, g, b = mist[1] * light.r, mist[2] * light.g, mist[3] * light.b
    drawTurned(sheet, p.look + k * sheet.count, x, y, z, cx, cy, half, half, angle, p.flip, r, g, b, thick * (1 - part), 0.06)
    if k < 15 then drawTurned(sheet, p.look + (k + 1) * sheet.count, x, y, z, cx, cy, half, half, angle, p.flip, r, g, b, thick * part, 0.06) end
end

local STRETCHED, TORN = 0.24, 0.36   -- seconds until a thread is at its full length and until it tears
local FALL = RB.Path.FALL
local SLOWING = 5                    -- how fast it loses speed
local TURNING, BY_AGE, PI = 4, 3.2, math.pi     -- radians a second

-- A thread leaves the wound, flies on, slower and slower, and is pulled down in an arc. It turns the way it flies.
local function drawThread(t, pi)
    local age = RB.now - t.born
    if age < 0 or age >= t.life then return end
    local light = RB.light(t.home, pi)
    if not light.seen then return end
    local frame
    if age < STRETCHED then
        local left = 1 - age / STRETCHED
        frame = 5.9 * (1 - left * left)
    elseif age < TORN then frame = 6
    else frame = 6 + 9.9 * (age - TORN) / (t.life - TORN) end
    local slowed = exp(-SLOWING * age)
    local far = t.push * (1 - slowed)
    local drop = FALL * age * age * 192
    if t.low then drop = min(drop, max(0, t.z - t.home.z) * 192) end
    local c, s = cos(t.angle), sin(t.angle)
    -- pixels a second along the way it was thrown, and down
    local along = t.push * SLOWING * slowed + 40
    local angle = t.angle
    if not t.low then
        -- One that was thrown up would turn over in a frame or two at the top of its arc, as if another string took its place. No faster than most turn.
        local turn = atan2(s * along + 2 * FALL * age * 192 * 0.6, c * along) - angle
        if turn > PI then turn = turn - 2 * PI elseif turn < -PI then turn = turn + 2 * PI end
        if not t.turnedAt or t.turnedAt > age then t.turned, t.turnedAt = 0, 0 end
        local most = TURNING * (age - t.turnedAt)
        t.turned, t.turnedAt = t.turned + max(-most, min(most, max(-BY_AGE * age, min(BY_AGE * age, turn)) - t.turned)), age
        angle = angle + t.turned
    end
    local half = t.length / 2
    -- its rear end starts in the wound
    local c2, s2 = cos(angle), sin(angle)
    local cx = (t.x - t.y) * 64 + c * far + c2 * half
    local cy = (t.x + t.y) * 32 - t.z * 192 + s * far + drop + s2 * half
    drawTurned(t.sheet, t.look + floor(frame) * t.sheet.count, t.x, t.y, t.z - drop / 192, cx, cy, half * 1.08, (t.long and half * 0.54 or half * 0.56) * t.wide, angle, t.flip,
        AIR[1] * light.r * t.dark, AIR[2] * light.g, AIR[3] * light.b, 1, 0.08)
end

local function smooth(x)
    x = max(0, min(1, x))
    return x * x * (3 - 2 * x)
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

-- Blood on windows: the game has drawn them only now.
local ON_WALLS = { FACE, FACE_SMALL }
local function drawWindows(pi)
    local view = views[pi]
    if not view then return end
    for k = 1, #ON_WALLS do
        local layer = ON_WALLS[k]
        for i = 1, #view.chunks do
            local set = view.chunks[i].views[pi]
            if set and set.late then drawList(set[layer], layer, true) end
        end
        if live.late then drawList(live[layer], layer, true) end
    end
end

local function anyWindows(pi)
    local view = views[pi]
    if not view then return false end
    if live.late then return true end
    for i = 1, #view.chunks do
        local set = view.chunks[i].views[pi]
        if set and set.late then return true end
    end
    return false
end

-- The game gives a picture to the graphics card when it is drawn for the first time, some of them have 16 MB. That must not happen with the first shot: after a
-- game was loaded each is drawn once, a pixel large and outside of the screen, one picture in a frame.
local shown = nil
local function showOnce()
    if shown == true then return end
    if not shown then
        shown = { n = 0 }
        for _, s in pairs(sheets) do shown[#shown + 1] = s end
        for n = 0, RB.TURNED_SHEETS - 1 do shown[#shown + 1] = n end
    end
    local s = shown[shown.n + 1]
    if not s then
        shown = true
        return
    end
    local texture
    if type(s) == "number" then texture = Floor.sheet(s) else texture = Shapes.texture(s) end
    if not texture then return end               -- still loading
    shown.n = shown.n + 1
    begin()
    getRenderer():renderPoly(texture, -90, -90, -89, -90, -89, -89, -90, -89, 1, 1, 1, 0.01, 0, 0, 0.001, 0, 0.001, 0.001, 0, 0.001)
    finish()
end

-- Java runs a piece of code slowly until it has been used some thousand times. In the logs one drawing call of blood in the air cost 0.04 ms with the first shots of a game and
-- 0.01 later, and the first frames of the first shot took 11 to 16 ms. So it is all rehearsed after a game was loaded: blood of every kind is drawn far outside of the screen,
-- ways of drops are worked out around the player and forgotten. A few in each frame, and not while real blood flies.
Render.rehearsals = 320       -- frames
local rehearsed = 0
local cast = nil

local function rehearse(player)
    rehearsed = rehearsed + 1
    prepare()
    local pi, x, y, z = player:getPlayerNum(), player:getX(), player:getY(), floor(player:getZ() + 0.01)
    local home = RB.tile(floor(x), floor(y), z)
    if not cast then
        cast = { hit = RB.Path.newEnd() }
        cast[1] = { kind = "puff", size = 40, thick = 0.8, turn = 0.1, look = 1, angle = 0.4, flip = 1, vx = 1, vy = 1, life = 0.9 }
        cast[2] = { kind = "thread", push = 40, length = 20, long = false, sheet = sheets.thread, look = 1, angle = 0.4, flip = 1, wide = 1, dark = 1, life = 0.6 }
        cast[3] = { kind = "thread", push = 50, length = 36, long = true, sheet = sheets.long, look = 1, angle = -0.6, flip = -1, wide = 1, dark = 1, life = 0.6 }
        cast[4] = { kind = "bit", role = "mark", size = 1, look = 2, vx = 2, vy = 1, vz = 0.4, life = 0.5 }
        cast[5] = { kind = "flesh", role = "flesh", size = 1, look = 1, vx = 1, vy = 1, vz = 0.4, life = 0.5 }
    end
    local quads = Meter.quads
    measureScreen(pi)
    measureCamera(pi)
    begin()
    Cover.begin()
    shiftX = shiftX - 200000
    for i = 1, 40 do
        local p = cast[(i - 1) % 5 + 1]
        p.x, p.y, p.z, p.home, p.born, p.turned, p.turnedAt = x, y, z + 0.5, home, RB.now - p.life * (i % 9 + 0.5) / 9, 0, 0
        if p.kind == "puff" then drawPuff(p, pi) elseif p.kind == "thread" then drawThread(p, pi) else drawDrop(p, pi) end
    end
    flush(pi)
    finish()
    Meter.quads = quads
    for i = 1, 5 do
        local a = (rehearsed * 5 + i) * 0.7
        local v = 1.5 + rehearsed % 4
        RB.Path.trace(cast.hit, home, x, y, z + 0.5, cos(a) * v, sin(a) * v, 0.3, nil, i % 2 == 0)
        RB.Path.free(home, x, y, z + 0.5, cos(a), sin(a), 1)
    end
    cast.hit.who = nil
    -- the map around the player, a few tiles in a frame, and now and then a whole shot
    for i = 0, 3 do
        local k = rehearsed * 4 + i
        local tile = RB.tile(home.x - 9 + k % 19, home.y - 9 + floor(k / 19) % 19, z)
        RB.edge(tile, RB.tile(tile.x - 1, tile.y, z))
        RB.edge(tile, RB.tile(tile.x, tile.y - 1, z))
    end
    if rehearsed % 2 == 0 then RB.Effects.rehearse(player, home, x, y, z + 0.5, rehearsed) end
end

function Render.air()
    showOnce()
    if rehearsed < Render.rehearsals and shown == true and #RB.Drops.air() == 0 and getPlayer() then rehearse(getPlayer()) end
    Meter.start()
    local air = RB.Drops.air()
    local count = #air
    local player = getPlayer()
    if player and (count > 0 or anyWindows(player:getPlayerNum())) then
        prepare()
        local pi, px, py, pz = player:getPlayerNum(), player:getX(), player:getY(), floor(player:getZ() + 0.01)
        measureScreen(pi)
        measureCamera(pi)
        begin()
        drawWindows(pi)
        Cover.begin(air)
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
        flush(pi)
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
    views, carrier, shown, rehearsed = {}, nil, nil, 0
    flown = 0
    Cover.reset()
    live = newSet()
end
