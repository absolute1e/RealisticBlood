-- Blood that lies still on the floor becomes a part of the floor.
--
-- The game keeps a picture of every map chunk and draws the floor into it only when something there has changed. Small
-- pictures hung on a floor object (its attached sprites, the way the game adds dirt and cracks) go into it too,
-- before the walls, and the bodies of the dead and everybody alive are drawn over it later. So this blood costs nothing
-- from one frame to the next, and it is always under the bodies.
--
-- Such a picture can be shifted but not turned, so there are sheets with every mark turned already (RB_Turned). It is
-- cut along the tiles: the shader of the floor shows a picture only inside the diamond of the tile it hangs on, so
-- the pieces meet without a gap and without overlapping.
-- The game does not know these pictures when it loads a save and leaves them out; they are hung up anew each time.
--
-- Blood on rugs and on furniture hangs on the rug or the piece of furniture itself, with the depth map of that object: so it is drawn right after it, only where its picture
-- is, it fades with it when the player would be hidden, and it goes when the thing is taken away. (On the floor below it could not be seen: a rug is a little higher than the
-- floor, and most furniture is drawn after everything else.) A rug does not fill its tiles, so blood on it hangs on the floor as well and goes on without a gap beside it.
--
-- Blood that has run down a wall becomes a part of the wall in the same way (the game hangs its own blood on walls like that): when
-- the wall is cut away so that the player can be seen, it goes and comes back together with it.
require "RealisticBlood/RB_Store"
require "RealisticBlood/RB_Turned"
require "RealisticBlood/RB_Meter"

local RB = RealisticBlood
local Store = RB.Store
local Floor = {}
RB.Floor = Floor

local floor, min, max, abs, cos, sin, atan2 = math.floor, math.min, math.max, math.abs, math.cos, math.sin, math.atan2
local PI = math.pi

local TURNED = RB.TURNED
local SHEET = 2048        -- width and height of the sheets in pixels
Floor.MOST_ON_TILE = 60   -- marks on one tile; the same for every quality, so that changing it never touches old blood
local PIECES = 40         -- pieces hung up in one frame at most, more while a game is being loaded
local MOST_ON_GRASS = 4   -- marks of one map chunk that are drawn over tufts of grass
local MOST_ON_THING = 14  -- marks on one piece of furniture: most furniture is drawn anew in every frame, and all that hangs on it
Floor.RUG, Floor.THING = 3, 4
local RUG, THING = Floor.RUG, Floor.THING

---------------------------------------------------------------- which picture

local function round(v) return floor(v + 0.5) end

-- The nearest place that is a whole pixel on the map: the game puts the pictures of the floor on whole pixels, and a mark must not
-- move when it becomes one of them.
-- zoom: a picture that is drawn larger goes to every second or fourth pixel, so that its own pixels fall on the edges of the tiles.
function Floor.toPixel(x, y, zoom)
    zoom = zoom or 1
    local a, b = round((x - y) * 64 / zoom) * zoom / 64, round((x + y) * 32 / zoom) * zoom / 32
    return (a + b) / 2, (b - a) / 2
end

-- The direction nearest to (dx, dy) that there is a picture for: its number and itself.
function Floor.direction(kind, dx, dy)
    local n = TURNED[kind].dirs
    local k = round(atan2(dy, dx) / (2 * PI) * n)
    if k < 0 then k = k + n end     -- the remainder of a negative number is negative in the Lua of the game
    k = k % n
    local a = k * 2 * PI / n
    return k, cos(a), sin(a)
end

-- Number of the size nearest to a half length, and that size.
function Floor.size(kind, along)
    local sizes, best = TURNED[kind].sizes, 1
    for i = 2, #sizes do
        if abs(sizes[i][1] - along) < abs(sizes[best][1] - along) then best = i end
    end
    return best, sizes[best][1], sizes[best][2]
end

-- The same for puddles, which may be of any size by the settings of the player. There are pictures for the usual ones; larger ones are the same
-- pictures drawn two or four times as large. Third: how many times.
function Floor.poolSize(kind, along)
    local sizes, best, half, zoom, off = TURNED[kind].sizes, 1, 0, 1, 99
    for z = 0, 2 do
        for i = 1, #sizes do
            local a = sizes[i][1] * 2 ^ z
            local d = max(a / along, along / a)
            if d < off then best, half, zoom, off = i, a, 2 ^ z, d end
        end
    end
    return best, half, zoom
end

function Floor.shapes(kind) return TURNED[kind].shapes end

---------------------------------------------------------------- pieces
-- A piece is a sprite of the game with a texture that shows a part of a sheet. Both are used again and again.

Floor.count = 0        -- pieces that hang now, for the debug counter

local sheets = {}
local spare = {}       -- by sheet and what they are for
local cells = {}       -- "floor" and "wall" records by tile key

local function sheetOf(n)
    local s = sheets[n]
    if not s then
        s = getTexture("media/textures/RB/RB_floor_" .. n .. ".png")
        sheets[n] = s
    end
    if s and s:isReady() then return s end
    return nil
end

-- The texture of a sheet, nil while it loads.
function Floor.sheet(n) return sheetOf(n) end

function Floor.preload()
    for n = 0, RB.TURNED_SHEETS - 1 do sheetOf(n) end
end

-- axis: nil for the floor, 1 for the west wall of a tile, 2 for its north wall, RUG and THING.
local function newPiece(n, axis)
    local sheet = sheetOf(n)
    if not sheet then return nil end
    -- With these two properties a sprite takes the depth map of the object it hangs on, if that has one. A north wall is as good as a rug.
    if axis and axis > 2 then axis = 2 end
    local key = n + (axis or 0) * 100
    local list = spare[key]
    if list and #list > 0 then
        local p = list[#list]
        list[#list] = nil
        return p
    end
    -- The game finds a texture for a sprite only by name. This one is put into its list under a name that is used for one
    -- after another, and the sprite keeps what it found.
    local texture = sheet:split("RB_piece", 0, 0, 1, 1):splitIcon()
    local sprite = IsoSprite.CreateSprite(IsoSpriteManager.instance)
    sprite:LoadSingleTexture("RB_piece_Icon")
    -- With this the game gives it the depth of a floor and cuts it off at the edges of the tile; otherwise it takes it for a whole block, and
    -- the parts that reach over the upper edges are drawn twice, by both tiles.
    if axis then
        -- With these it takes the depth of its wall, and at a corner it is drawn with its own side only.
        sprite:getProperties():set("WallOverlay")
        sprite:getProperties():set(axis == 1 and "attachedW" or "attachedN")
    else sprite:getProperties():set("FloorOverlay") end
    return { sheet = key, texture = texture, sprite = sprite }
end

-- Making a piece takes the game much longer than using it again. The first shots need hundreds: they are made while the game is being loaded, a few in
-- each frame. Returns true while there is more to do.
local READY = 60         -- of each sheet
local warming = -1
function Floor.warm()
    if warming >= RB.TURNED_SHEETS then return false end
    local n = max(0, warming)
    if warming < 0 then
        warming = 0
        return true
    end
    if not sheetOf(n) then return true end       -- still loading
    local list = spare[n] or {}
    local many = #list
    local new = {}
    -- what is there already must not be handed out again
    spare[n] = nil
    for i = 1, min(8, READY - many) do new[i] = newPiece(n) end
    for i = 1, #new do list[#list + 1] = new[i] end
    spare[n] = list
    if #list >= READY then warming = warming + 1 end
    return true
end

local function giveBack(p)
    Floor.count = Floor.count - 1
    p.inst, p.cell, p.mark, p.at, p.second = nil, nil, nil, nil, nil
    local list = spare[p.sheet]
    if not list then
        list = {}
        spare[p.sheet] = list
    end
    if #list < 3000 then list[#list + 1] = p end
end

---------------------------------------------------------------- the floor of a tile

local function keyOf(x, y, z, axis) return (((axis or 0) * 128 + z + 32) * 1048576 + y) * 1048576 + x end

-- The uppermost layer of the floor.
-- Second: whether tufts of grass stand on it. They are objects of their own, which the game draws over the floor.
local function floorObject(square)
    local objects = square:getObjects()
    local best, grass = nil, false
    for i = 0, objects:size() - 1 do
        local object = objects:get(i)
        local props = object:getProperties()
        if props then
            if props:has(IsoFlagType.solidfloor) or props:get("RenderLayer") == "Floor" then best = object
            elseif RB.isRug(object, props) then
                -- it is no grass
            elseif props:has(IsoFlagType.canBeRemoved) or props:has(IsoFlagType.attachedFloor) then grass = true end
        end
    end
    return best or square:getFloor(), grass
end

local function cellAt(x, y, z)
    local key = keyOf(x, y, z)
    local cell = cells[key]
    if cell and cell.object then return cell end
    local square = getCell():getGridSquare(x, y, z)
    if not square then return nil end
    local object, grass = floorObject(square)
    if not object then return nil end
    if not cell then
        cell = { x = x, y = y, z = z, pieces = {} }
        cells[key] = cell
    end
    cell.object, cell.square, cell.grass = object, square, grass
    cell.cover = RB.tile(x, y, z).mat.cover
    return cell
end

local things = {}      -- cells of rugs and furniture
local turn = 0

-- A rug or a piece of furniture on a tile. name: of its sprite, nil for any rug. Returns nil if it is not there, false if the map is not.
local function thingAt(x, y, z, kind, name)
    -- there may be two pieces of furniture on a tile
    local key = keyOf(x, y, z, kind)
    if kind == THING then key = floor(x) .. "," .. floor(y) .. "," .. floor(z) .. "," .. name end
    local cell = cells[key]
    if cell and cell.object and (not name or cell.name == name) then return cell end
    local square = getCell():getGridSquare(x, y, z)
    if not square then return false end
    local objects = square:getObjects()
    local found, called = nil, nil
    for i = 0, objects:size() - 1 do
        local object = objects:get(i)
        local sprite, props = object:getSprite(), object:getProperties()
        local own = sprite and sprite:getName()
        if own and props and (own == name or not name) and (kind ~= RUG or RB.isRug(object, props)) then found, called = object, own end
    end
    if not found then return nil end
    -- another one of the same tile: what hangs there keeps its own cell
    cell = { x = x, y = y, z = z, axis = kind, pieces = {}, object = found, square = square, name = called, fade = 1, key = key, at = RB.now }
    cells[key] = cell
    things[#things + 1] = cell
    return cell
end

-- What hangs on walls (axis 1 and 2) is not used at present: the runs did, but they are too thin for it. It is for the large marks.
-- The wall on the west side (axis 1) or north side (axis 2) of a tile. Doors, and walls with a window, are not only one object and may
-- change: nil, their blood is drawn by the mod.
local function wallAt(x, y, z, axis)
    local key = keyOf(x, y, z, axis)
    local cell = cells[key]
    if cell and cell.object then return cell end
    local square = getCell():getGridSquare(x, y, z)
    if not square then return nil end
    local object = square:getWall(axis == 2)
    if not object or instanceof(object, "IsoDoor") or instanceof(object, "IsoWindow") then return nil end
    local props = object:getProperties()
    if props:has(axis == 2 and IsoFlagType.DoorWallN or IsoFlagType.DoorWallW) or props:has(axis == 2 and IsoFlagType.WindowN or IsoFlagType.WindowW) then return nil end
    cell = { x = x, y = y, z = z, axis = axis, pieces = {}, object = object, square = square }
    cells[key] = cell
    return cell
end

-- The game takes no notice of the colour such a sprite is given: it puts the light of the tile in its place. The colour of blood is in the picture.
local white = nil

local function hang(cell, p)
    if not white then white = ColorInfo.new(1, 1, 1, 1) end
    if cell.axis then
        -- Where a wall is cut away the game only knows the place a picture has inside its own frame, not how far the sprite is shifted.
        p.texture:setOffsetX(p.sx)
        p.texture:setOffsetY(p.sy)
        cell.object:AttachExistingAnim(p.sprite, 0, 0, false, 0, false, 0, white)
    else
        -- the numbers say how far the sprite is shifted to the left and up
        cell.object:AttachExistingAnim(p.sprite, -p.sx, -p.sy, false, 0, false, 0, white)
    end
    local list = cell.object:getAttachedAnimSprite()
    p.inst, p.cell = list:get(list:size() - 1), cell
    local alpha = p.alpha * (cell.fade or 1)
    p.inst:SetAlpha(alpha)
    p.inst:SetTargetAlpha(alpha)
end

local function takeDown(cell, p)
    if not p.inst or not cell.object then return end
    local list = cell.object:getAttachedAnimSprite()
    if list then
        local i = list:indexOf(p.inst)
        if i >= 0 then cell.object:RemoveAttachedAnim(i) end
    end
    p.inst = nil
end

-- New pieces go on top of the older ones. Of one mark the dry layer is hung up first, below the fresh one, before it can be seen; the
-- frame that follows may lie on top of the one that fades out, because it is a part of it. So nothing ever has to be put in order.
local function remove(p)
    local cell = p.cell
    if cell then
        takeDown(cell, p)
        local pieces, n = cell.pieces, 0
        for i = 1, #pieces do
            if pieces[i] ~= p then
                n = n + 1
                pieces[n] = pieces[i]
            end
        end
        pieces[#pieces] = nil
        if p.layer == 1 and not p.second then cell.marks = (cell.marks or 1) - 1 end
    end
    giveBack(p)
end

-- Where the floor of a tile is thick with blood, what lies lowest cannot be seen any more. The game has to go through every piece each
-- time it draws the picture of a chunk anew, so the lowest ones are taken down there, small marks before large ones.
local function thinOut(cell, mark)
    local pieces, victim = cell.pieces, nil
    for i = 1, #pieces do
        local m = pieces[i].mark
        if m ~= mark then
            if m.small then
                victim = m
                break
            end
            victim = victim or m
        end
    end
    if not victim or not victim.hung then return end
    local hung, n, count = victim.hung, 0, #victim.hung
    for i = 1, count do
        local p = hung[i]
        if p.cell == cell then remove(p) else
            n = n + 1
            hung[n] = p
        end
    end
    for i = count, n + 1, -1 do hung[i] = nil end
    -- it is not hung up here again when it dries
    local places = victim.places
    for i = #places, 1, -1 do
        if places[i].cell == cell then table.remove(places, i) end
    end
    if victim.height and #hung == 0 then Store.remove(victim) end
end

local function insert(cell, p)
    -- every mark has one dry layer: they are counted, not the layers that come and go while it dries
    if p.layer == 1 and not p.second then
        if (cell.marks or 0) >= (cell.axis == THING and MOST_ON_THING or Floor.MOST_ON_TILE) then thinOut(cell, p.mark) end
        cell.marks = (cell.marks or 0) + 1
    end
    cell.pieces[#cell.pieces + 1] = p
    hang(cell, p)
end

---------------------------------------------------------------- how a mark looks now

-- The one place that says what colour blood has. The pictures for the floor are painted with these colours, and whatever is still
-- drawn the usual way is tinted with them. Boards, tiles and concrete: "hard"; grass, earth, sand and carpet: "soft".
function RB.colours(mat) return mat.colours or RB.COLOURS[mat.look == "smooth" and "hard" or "soft"] end

local DRY, FRESH_NEXT, FRESH, GLOSS = 1, 2, 3, 4      -- the pictures a mark may need at the same time
local GONE = 99                                      -- no frame: this layer has nothing left

local look = { frame = { 0, 0, 0, 0 }, alpha = { 0, 0, 0, 0 } }

-- Of the time between two frames the first part shows just one of them.
local function mix(part) return max(0, (part - 0.4) / 0.6) end

-- Fills in the frames and strengths. Frames of the sheets: 0 to 4 are the fresh layer after 0, 3, 6, 9, 12 of 15 steps, 5 is the dry one (of
-- marks that vanish 5 to 9, the same steps again), 6 the shine of puddles. Returns nil if nothing is to be seen, false if the mark is gone for good.
local function lookAt(m)
    local frame, alpha = look.frame, look.alpha
    for i = 1, 4 do frame[i], alpha[i] = GONE, 0 end
    local wash = RB.washed(m, m.tile)
    if wash >= 1 then return false end
    local mat = m.height and RB.MATERIALS.Wood or m.tile.mat
    local all, fresh, last
    if m.isPool and m.full then
        -- it stopped half way: its outline stays, only the colour changes
        local s = RB.Pools.stage(m)
        if not s then return nil end
        frame[DRY], alpha[DRY] = 1, min(1, s.aged * 14)
        frame[FRESH], alpha[FRESH] = 0, 1 - s.aged
        return look, 1 - wash
    elseif m.axis then
        local s = RB.stage(m)
        if not s then return s end
        all = (1 - wash) * m.alpha
        frame[DRY], alpha[DRY] = 5, s.dry
        if s.fresh then fresh, last = s.fresh / 3, 5 end
    elseif m.isPool then
        local s = RB.Pools.stage(m)
        if not s then return nil end
        all = 1 - wash
        frame[DRY], alpha[DRY] = 5, s.dry
        if s.wet > 0 then fresh, last = (s.frame - 14) / 3, 14 / 3 end
        if m.kind == "pool" then frame[GLOSS], alpha[GLOSS] = 6, 0.16 * s.gloss * mat.gloss end
    else
        local s = RB.stage(m)
        if not s then return s end
        all = (1 - wash) * (mat.look == "smooth" and 0.95 or 0.4 + 0.45 * mat.marks)
        if m.kind == "flesh" then
            frame[DRY], alpha[DRY] = 1, s.dry > 0 and 1 or 0
            frame[FRESH], alpha[FRESH] = 0, s.fresh and (s.dry > 0 and 1 - s.fresh / RB.LAST or 1) or 0
            return look, 1 - wash
        end
        if m.small then
            -- the dry layer vanishes the same way the fresh one did before
            local k = round(s.eaten / 3)
            frame[DRY], alpha[DRY] = 5 + min(k, 4), k < 5 and s.dry * 0.92 or 0
        else frame[DRY], alpha[DRY] = 5, s.dry end
        if s.fresh then fresh, last = s.fresh / 3, 5 end
    end
    if fresh then
        local k = max(0, min(4, floor(fresh)))
        local part = mix(max(0, fresh - k))
        frame[FRESH], alpha[FRESH] = k, 1 - part
        if part > 0 and k < 4 then frame[FRESH_NEXT], alpha[FRESH_NEXT] = k + 1, 1 end
    end
    return look, all
end

local MIN = 0.01

---------------------------------------------------------------- hanging up

-- True if a mark can become a part of the floor or of a wall. Blood on tables, stairs and in snow (the game draws snow over the floor) cannot.
function Floor.takes(m)
    return m.turned ~= nil and not m.axis and not m.life and not m.noFloor and (m.height and m.onto ~= nil or not m.height and not m.tile.stairs and not m.tile.snow)
end

local function setLook(p, frame, alpha)
    local w = p.w
    if p.frame ~= frame then
        p.frame = frame
        p.texture:setRegion(p.u + frame * p.step, p.v, w, p.h)
        if p.zoom > 1 then
            -- the part of the sheet stays, only the size it is drawn at grows
            p.texture:setWidth(w * p.zoom)
            p.texture:setHeight(p.h * p.zoom)
        end
    end
    if p.alpha ~= alpha then
        p.alpha = alpha
        if p.inst then
            local seen = alpha * (p.cell and p.cell.fade or 1)
            p.inst:SetAlpha(seen)
            p.inst:SetTargetAlpha(seen)
        end
    end
end

-- The strength of a layer on this place: on cloth nothing shines, and marks are a little weaker.
local function toned(at, layer, alpha)
    if not at.cloth then return alpha end
    if layer == GLOSS then return 0 end
    return floor(alpha * (at.dim or 1) * 50 + 0.5) / 50
end

-- One layer of a mark on one tile. at: where the picture is in its sheet and on the tile. second: the same once more, on top of the first.
local function addPiece(m, at, layer, frame, alpha, second)
    local p = newPiece(at.sheet, at.cell.axis)
    if not p then return nil end
    p.mark, p.layer, p.at, p.second = m, layer, at, second
    p.u, p.v, p.w, p.h, p.step, p.sx, p.sy, p.zoom = at.u, at.v, at.w, at.h, at.step, at.sx, at.sy, at.zoom or 1
    p.frame, p.alpha = nil, 0
    setLook(p, frame, toned(at, layer, alpha))
    insert(at.cell, p)
    Floor.count = Floor.count + 1
    m.hung[#m.hung + 1] = p
    -- Most of a splash is thin, and the pale joints of tiles show through it as if they lay on top. Twice the same picture is the same blood in
    -- the same place, only dense. Not puddles: they are dense already and are drawn once while they grow.
    if at.cell.cover and not second and not m.isPool then addPiece(m, at, layer, frame, alpha, true) end
    return p
end

-- What a layer shows now: its frame and strength; strength 0 if nothing.
local function shown(state, layer, all)
    local frame, alpha = state.frame[layer], floor(state.alpha[layer] * all * 50 + 0.5) / 50
    if frame >= GONE or alpha < MIN then return 0, 0 end
    return frame, alpha
end

-- Where a turned picture is: its sheet, the place and size there, and how far its corner is from the middle of the mark. Nil while the sheet loads.
local function pictureOf(turned, size, shape, dir, ground)
    local t = TURNED[turned]
    if t.grounds < 2 then ground = 0 end
    local at, i = t.at, (((ground * #t.sizes + size - 1) * t.shapes + shape) * t.dirs + dir) * 7
    if not sheetOf(at[i + 1]) then return nil end
    return { sheet = at[i + 1], u = at[i + 2], v = at[i + 3], w = at[i + 4], h = at[i + 5], left = at[i + 6], top = at[i + 7] }
end

-- What a mark looks like on a rug: soaked in. A puddle takes one of the soft pictures there, everything else its own picture in the colours of soft ground.
local function clothPicture(m)
    local pic
    if m.isPool then pic = pictureOf(m.full and "soft_" .. m.full or "soft", m.size, RB.Pools.soakShape(m), m.dir, 0)
    else pic = pictureOf(m.turned, m.size, m.shape, m.dir, 1) end
    if pic and not m.isPool and m.kind ~= "flesh" and m.tile.mat.look == "smooth" then pic.dim = (0.4 + 0.45 * RB.MATERIALS.Carpet.marks) / 0.95 end
    return pic
end

-- Works out where the pieces of a mark go. Nil if the map or a sheet is not there yet.
local function plan(m)
    local t = TURNED[m.turned]
    local ground = t.grounds == 2 and not m.height and m.tile.mat.look ~= "smooth" and 1 or 0
    local index = (((ground * #t.sizes + m.size - 1) * t.shapes + m.shape) * t.dirs) + m.dir
    local at, i = t.at, index * 7
    local sheet, u, v, w, h = at[i + 1], at[i + 2], at[i + 3], at[i + 4], at[i + 5]
    if not sheetOf(sheet) then return nil end
    local z = m.tile.z
    local mx, my = m.midX or m.x, m.midY or m.y
    -- the picture on the map, in pixels
    local zoom = m.zoom or 1
    local left, top = round((mx - my) * 64 / zoom) * zoom + at[i + 6] * zoom, round((mx + my) * 32 / zoom) * zoom - z * 192 + at[i + 7] * zoom
    w, h = w * zoom, h * zoom
    local home = RB.tile(m.tile.x, m.tile.y, z)
    if not m.height then home = RB.tile(floor(m.x), floor(m.y), z) end
    if not home.square then return nil end
    local places, count = {}, 0
    -- A part of the picture on the object of a cell. frame: the upper left corner of the picture of that tile, 128 x 256 pixels large.
    local function place(cell, a, b, c, d, x0, frame)
        count = count + 1
        places[count] = { cell = cell, sheet = sheet, u = u + (a - left) / zoom, v = v + (b - top) / zoom, w = (c - a) / zoom, h = (d - b) / zoom, step = w / zoom + 1, sx = a - x0, sy = b - frame, zoom = zoom }
    end
    if m.height then
        -- on furniture: only what is on its picture will be seen
        top = top - round((m.height - z) * 192)
        local there = 0
        for i = 1, #m.onto do
            local o = m.onto[i]
            local cell = not o.gone and thingAt(o.x, o.y, z, THING, o.name)
            if cell == false and not o.gone then return nil end
            if cell then
                there = there + 1
                local x0, frame = (o.x - o.y) * 64 - 64, (o.x + o.y) * 32 - z * 192 - 192
                local a, b, c, d = max(left, x0), max(top, frame), min(left + w, x0 + 128), min(top + h, frame + 256)
                if c > a and d > b then place(cell, a, b, c, d, x0, frame) end
            else o.gone = true end
        end
        m.lost = there == 0
        m.pieces, m.places, m.planned = nil, places, true
        m.sheet, m.left, m.top, m.u, m.v, m.w, m.h = sheet, left, top, u, v, w, h
        return true
    end
    -- Which rugs a mark came down on is found out once, when it is new. One that is laid over old blood later hides it.
    local new = not m.onto and not m.restored
    if new then m.onto = {} end
    -- on a rug a puddle has another picture, which may reach a little further
    local more, cloth = m.isPool and 1 or 0, nil
    local low, high = floor((top + z * 192) / 32) - 2 - more, floor((top + h + z * 192) / 32) + 1 + more
    for sum = low, high do
        for dif = floor(left / 64) - 1 - more, floor((left + w) / 64) + 1 + more do
            if (sum + dif) % 2 == 0 then
                local tx, ty = (sum + dif) / 2, (sum - dif) / 2
                local x0, y0 = dif * 64 - 64, sum * 32 - z * 192     -- upper left corner of the square around the diamond
                -- whether a part of a picture is on this tile: the corners of that square do not belong to it
                local function touches(a, b, c, d)
                    if c <= a or d <= b then return false end
                    local ex, ey = max(0, max(a - x0 - 64, 64 + x0 - c)), max(0, max(b - y0 - 32, 32 + y0 - d))
                    return ex / 64 + ey / 32 < 1
                end
                local a, b = max(left, x0), max(top, y0)
                local c, d = min(left + w, x0 + 128), min(top + h, y0 + 64)
                local own = touches(a, b, c, d)
                local tile = (own or more > 0) and RB.tile(tx, ty, z) or nil
                if tile and tile.solid and not tile.stairs and (own or tile.rug) and RB.Shapes.reach(home, tx, ty) then
                    local on = nil
                    for i = 1, m.onto and #m.onto or 0 do
                        if m.onto[i].x == tx and m.onto[i].y == ty then on = m.onto[i] end
                    end
                    if new then
                        local rug = thingAt(tx, ty, z, RUG)
                        if rug then
                            on = { x = tx, y = ty, kind = RUG, name = rug.name }
                            m.onto[#m.onto + 1] = on
                        end
                    end
                    local rug = on and not on.gone and thingAt(tx, ty, z, RUG, on.name)
                    -- the rug it lay on is gone, and that blood with it
                    if on and rug == nil then on.gone = true end
                    if not (on and on.gone) then
                        local cell = own and cellAt(tx, ty, z)
                        if cell then place(cell, a, b, c, d, x0, y0 - 192) end
                        if rug then
                            cloth = cloth or clothPicture(m)
                            if not cloth then return nil end
                            local l, t = round((mx - my) * 64 / zoom) * zoom + cloth.left * zoom, round((mx + my) * 32 / zoom) * zoom - z * 192 + cloth.top * zoom
                            local e, f = max(l, x0), max(t, y0)
                            local g, k = min(l + cloth.w * zoom, x0 + 128), min(t + cloth.h * zoom, y0 + 64)
                            local function lie(e, f, g, k)
                                if not touches(e, f, g, k) then return end
                                count = count + 1
                                places[count] = { cell = rug, sheet = cloth.sheet, u = cloth.u + (e - l) / zoom, v = cloth.v + (f - t) / zoom, w = (g - e) / zoom, h = (k - f) / zoom,
                                    step = cloth.w + 1, sx = e - x0, sy = f - y0 + 192, zoom = zoom, cloth = true, dim = cloth.dim }
                            end
                            local r = tile.rug
                            if m.isPool and r then
                                -- The depth map of a rug fills its tile, also where the rug itself does not: the puddle is cut along the edge of the cloth, two rows of pixels at a time.
                                local high = max(2, zoom)
                                local from, e0, g0 = f, nil, nil
                                for row = f, k, high do
                                    local s = (row + high / 2 - y0) / 32
                                    local e1 = max(e, round((x0 + 64 + max(2 * r[1] - s, s - 2 * r[4]) * 64 - l) / zoom) * zoom + l)
                                    local g1 = min(g, round((x0 + 64 + min(2 * r[2] - s, s - 2 * r[3]) * 64 - l) / zoom) * zoom + l)
                                    if e1 ~= e0 or g1 ~= g0 then
                                        if e0 and g0 > e0 then lie(e0, from, g0, row) end
                                        from, e0, g0 = row, e1, g1
                                    end
                                end
                                if e0 and g0 > e0 then lie(e0, from, g0, k) end
                            else lie(e, f, g, k) end
                        end
                    end
                end
            end
        end
    end
    m.pieces, m.places, m.planned = nil, places, true
    m.sheet, m.left, m.top, m.u, m.v, m.w, m.h = sheet, left, top, u, v, w, h
    return true
end

-- Tufts of grass would hide the blood under them. A few large marks of each map chunk lie on top of them and are drawn by the mod instead; the
-- others are a part of the floor and seen between the tufts. This is decided once for a mark and never changes, and both use the same pictures.
local function overGrass(m)
    local c = m.chunk
    if m.small or m.isPool or (c.onGrass or 0) >= MOST_ON_GRASS then return end
    local grass = false
    for k = 1, #m.places do grass = grass or m.places[k].cell.grass end
    if not grass then return end
    local quads = RB.Shapes.picture(m.tile, m.left, m.top, m.w, m.h, m.u, m.v, SHEET)
    if not quads then return end
    m.onGrass, c.onGrass, m.places = quads, (c.onGrass or 0) + 1, {}
    Store.changed(c)
    m.version = c.version
    Store.wake(m)
end

-- Hangs up a mark. Returns how many pieces, or nil if the map or a sheet is not there yet.
local function hangUp(m)
    local state, all = lookAt(m)
    if not state then return state == false and 0 or nil end
    if not m.planned and not plan(m) then return nil end
    m.planned = nil
    if m.lost then
        Store.remove(m)
        return 1
    end
    if m.onGrass then m.places = {} elseif not m.axis and not m.height then overGrass(m) end
    local places = m.places
    local count = #places
    m.hung = {}
    for layer = 1, 4 do
        local frame, alpha = shown(state, layer, all)
        if alpha > 0 or layer == DRY then
            for k = 1, count do
                if not addPiece(m, places[k], layer, frame, alpha) then break end
            end
        end
    end
    return max(1, count * 2)
end

-- What each layer of a mark over the grass shows now, given to act(frame, strength). False if nothing is left of it.
function Floor.layers(m, act)
    local state, all = lookAt(m)
    if not state then return state end
    for layer = 1, 4 do
        local frame, alpha = shown(state, layer, all)
        if alpha > 0 then act(m, frame, alpha) end
    end
    return true
end

local function markDirty(cell)
    if cell.square then cell.square:invalidateRenderChunkLevel(FBORenderChunk.DIRTY_REDRAW) end
end

function Floor.takeDown(m)
    local hung = m.hung
    if not hung then return end
    m.hung = nil
    for i = 1, #hung do remove(hung[i]) end
end

local function dirtyPlaces(m)
    for i = 1, #m.places do
        local cell = m.places[i].cell
        if cell.dirtyAt ~= Floor.frame then
            cell.dirtyAt = Floor.frame
            markDirty(cell)
        end
    end
end

-- Brings the pieces of a mark up to date: layers that begin to show are added, those that are gone are taken down.
local has = { false, false, false, false }
local STEP = 0.12
local function washing(m) return RB.raining and m.tile.outside end
local function refresh(m)
    local hung = m.hung
    if not hung then return end
    local state, all = lookAt(m)
    if state == false then
        Store.remove(m)
        return
    end
    if not state then return end
    local changed = false
    for layer = 1, 4 do has[layer] = false end
    -- once no fresh blood is left only the dry layer stays
    local onlyDry = state.alpha[DRY] > 0.5 and state.alpha[FRESH] < MIN and state.alpha[FRESH_NEXT] < MIN
    local keep, n = 0, #hung
    -- Blood dries in steps: small changes wait, because every one makes the game draw the picture of the chunk anew.
    local step = onlyDry or washing(m)
    for i = 1, n do
        local p = hung[i]
        local frame, alpha = shown(state, p.layer, all)
        alpha = toned(p.at, p.layer, alpha)
        if (alpha > 0 and frame ~= p.frame) or abs(alpha - p.alpha) >= STEP then step = true end
    end
    if not step then return end
    for i = 1, n do
        local p = hung[i]
        has[p.layer] = true
        if onlyDry and p.layer ~= DRY then
            remove(p)
        else
            local frame, alpha = shown(state, p.layer, all)
            alpha = toned(p.at, p.layer, alpha)
            if alpha == 0 then frame = p.frame end
            keep = keep + 1
            hung[keep] = p
            if frame ~= p.frame or alpha ~= p.alpha then
                setLook(p, frame, alpha)
                changed = true
            end
        end
    end
    for i = n, keep + 1, -1 do hung[i] = nil end
    for layer = FRESH_NEXT, GLOSS do
        if not has[layer] and not onlyDry then
            local frame, alpha = shown(state, layer, all)
            if alpha > 0 then
                for k = 1, #m.places do addPiece(m, m.places[k], layer, frame, alpha) end
            end
        end
    end
    if changed then dirtyPlaces(m) end
    return m.hung ~= nil
end

---------------------------------------------------------------- rugs and furniture that change

-- The object of a cell is not on its tile any more: the blood on it is gone. Of a rug also what hangs on the floor right under it.
local function goneFrom(cell)
    local under = cell.axis == RUG and cells[keyOf(cell.x, cell.y, cell.z)] or nil
    local marks, count = {}, 0
    for i = 1, #cell.pieces do
        local m = cell.pieces[i].mark
        if not marks[m] then
            marks[m], count = true, count + 1
            marks[count] = m
        end
    end
    for i = 1, count do
        local m = marks[i]
        for k = 1, m.onto and #m.onto or 0 do
            local o = m.onto[k]
            if o.x == cell.x and o.y == cell.y and o.kind == cell.axis then o.gone = true end
        end
        local hung, n = m.hung or {}, 0
        for k = 1, #hung do
            local p = hung[k]
            if p.cell == cell or under and p.cell == under then remove(p) else
                n = n + 1
                hung[n] = p
            end
        end
        for k = #hung, n + 1, -1 do hung[k] = nil end
        for k = #m.places, 1, -1 do
            local c = m.places[k].cell
            if c == cell or under and c == under then table.remove(m.places, k) end
        end
        if n == 0 then Store.remove(m) end
    end
    if under then markDirty(under) end
end

local WATCH = 40        -- things looked at in one frame

-- Whether they are still there, and how far the game shows them.
function Floor.watch()
    local count = #things
    for _ = 1, min(WATCH, count) do
        turn = turn % count + 1
        local cell = things[turn]
        local current = cells[cell.key] == cell
        if current and #cell.pieces > 0 then
            local square = getCell():getGridSquare(cell.x, cell.y, cell.z)
            -- another square: its chunk was loaded anew and everything is hung up again there
            if square and square == cell.square then
                if square:getObjects():indexOf(cell.object) < 0 then
                    goneFrom(cell)
                    cells[cell.key], current = nil, false
                else
                    local fade = cell.object:getAlpha(0)
                    if abs(fade - cell.fade) > 0.01 or fade == 1 and cell.fade ~= 1 then
                        cell.fade = fade
                        for i = 1, #cell.pieces do
                            local p = cell.pieces[i]
                            if p.inst then
                                p.inst:SetAlpha(p.alpha * fade)
                                p.inst:SetTargetAlpha(p.alpha * fade)
                            end
                        end
                        -- shown in full it may be a part of the picture of the chunk again
                        if fade == 1 then markDirty(cell) end
                    end
                end
            end
        end
        -- blood may still be on its way there
        if not current or #cell.pieces == 0 and RB.now - cell.at > 20 then
            if current then cells[cell.key] = nil end
            things[turn] = things[count]
            things[count] = nil
            count = count - 1
            turn = turn - 1
            if count == 0 then break end
        end
    end
end

---------------------------------------------------------------- the work of a frame

Floor.frame = 0
local queue, first, last = {}, 1, 0        -- marks waiting to be hung up
local loading = 0                 -- frames in which more may be done

function Floor.add(m)
    -- what lies on walls, tables, stairs and in snow has no picture for the floor
    if m.waiting or m.hung or not Floor.takes(m) then return end
    m.waiting = true
    last = last + 1
    queue[last] = m
end

-- A mark that is still on its way: blood that flies. Its pieces are worked out before it lands, a few in a frame, and are hung up when it does.
local coming = {}
local PLANS = 4

function Floor.await(m)
    if RB.now >= m.born then Floor.add(m) else coming[#coming + 1] = m end
end

local function landing()
    local left, n, count = PLANS, 0, #coming
    for i = 1, count do
        local m = coming[i]
        if not m.gone then
            if left > 0 and RB.isLate() then left = 0 end
            if left > 0 and not m.planned and (not RB.Effects.busy() or m.born - RB.now < 0.1) then
                left = left - 1
                local ok = pcall(plan, m)
                if not ok then m.planned = nil end
            end
            if RB.now >= m.born then Floor.add(m) else
                n = n + 1
                coming[n] = m
            end
        end
    end
    for i = count, n + 1, -1 do coming[i] = nil end
end

-- Seconds until a mark looks different.
local function nextChange(m)
    if RB.raining and m.tile.outside then return 5 end
    if m.isPool then
        if RB.Pools.isDry(m) then return 99999 end
        return max(3, m.dry * RB.drySpeed() / 30)
    end
    if not RB.isDry(m) then return max(3, m.dry * RB.drySpeed() / 20) end
    if m.small and not RB.keepsSmall() then return max(3, min(RB.fadesIn(m) > 0 and RB.fadesIn(m) or 99999, m.fade * RB.fadeSpeed() / 5)) end
    return 99999
end

-- One mark that cannot be hung up must not stop the others: it is drawn the other way from then on.
local told = false
local function tryHangUp(m)
    local ok, n = pcall(hangUp, m)
    if ok then return n end
    if not told then
        told = true
        print("[RB] a mark could not become a part of the floor: " .. tostring(m.turned) .. ", " .. tostring(n))
    end
    m.noFloor = true
    if m.hung then Floor.takeDown(m) end
    Store.changed(m.chunk)
    return 0
end

local function hangQueue()
    local budget = loading > 0 and PIECES * 8 or PIECES
    if loading > 0 then loading = loading - 1 end
    local tries = 0
    while first <= last and budget > 0 and tries < 60 do
        local m = queue[first]
        queue[first] = nil
        first = first + 1
        tries = tries + 1
        m.waiting = nil
        if not m.gone and not m.hung then
            -- nil: its part of the map is not there. The mark stays and is asked for again when the chunk comes (chunkLoaded, check).
            local n = tryHangUp(m)
            if not n and not m.noFloor then m.chunk.pending = true end
            if n then
                budget = budget - n
                m.refreshAt = RB.now + nextChange(m)
                if n == 0 then m.noFloor = true end
                if m.chunk.refreshAt == nil or m.refreshAt < m.chunk.refreshAt then m.chunk.refreshAt = m.refreshAt end
            end
        end
    end
    if first > last then first, last = 1, 0 end
end

-- One map chunk is looked after at a time: its blood dries together, so that the game has to draw its picture
-- anew only once in a while.
function Floor.dry(c)
    if RB.now < (c.refreshAt or 0) then return false end
    local soonest = 99999999
    -- in one go if possible: every part of the work makes the game draw the picture of the chunk again
    local budget = 400
    for pass = 1, 2 do
        local list = pass == 1 and c.marks or c.pools
        for i = 1, #list do
            local m = list[i]
            if m.hung and not m.gone then
                if (m.refreshAt or 0) <= RB.now + 3 then
                    if budget > 0 then
                        budget = budget - (refresh(m) and #m.hung + 4 or 1)
                        m.refreshAt = RB.now + nextChange(m)
                    end
                end
                if not m.gone and m.refreshAt < soonest then soonest = m.refreshAt end
            end
        end
    end
    c.refreshAt = max(RB.now + (budget > 0 and 6 or 0.05), soonest)
    if budget <= 0 then c.refreshAt = RB.now + 0.05 end
    return true
end

function Floor.update()
    Floor.frame = Floor.frame + 1
    if #coming > 0 then landing() end
    if first <= last then hangQueue() end
    if #things > 0 then Floor.watch() end
end

-- True if a mark is a part of the floor. The game draws the picture of a chunk anew in the same frame in which something is hung up there, so
-- it is never drawn twice or not at all.
function Floor.shows(m) return m.hung ~= nil end

---------------------------------------------------------------- the map comes and goes

-- The pictures were lost with the old floor objects: hang everything up again.
local function forget(c)
    for pass = 1, 2 do
        local list = pass == 1 and c.marks or c.pools
        for i = 1, #list do
            local m = list[i]
            if m.hung then
                for k = 1, #m.hung do
                    local p = m.hung[k]
                    local cell = p.cell
                    -- a part of it may lie on a neighbour that was there all the time
                    if cell and cells[cell.key or keyOf(cell.x, cell.y, cell.z, cell.axis)] == cell then remove(p) else giveBack(p) end
                end
                m.hung = nil
            end
            m.planned = nil
            if not m.gone and not m.isLive and RB.now >= m.born then Floor.add(m) end
        end
    end
end

function Floor.chunkLoaded(chunk)
    local square = nil
    for z = 0, 1 do square = square or chunk:getGridSquare(0, 0, z) end
    if not square then return end
    local cx, cy = floor(square:getX() / 8), floor(square:getY() / 8)
    local any = false
    for z = -2, 8 do
        local here = false
        -- marks of the neighbours may reach into it
        for ny = cy - 1, cy + 1 do
            for nx = cx - 1, cx + 1 do here = here or Store.chunk(nx, ny, z) ~= nil end
        end
        if here then
            any = true
            for y = cy * 8, cy * 8 + 7 do
                for x = cx * 8, cx * 8 + 7 do
                    for axis = 0, 2 do cells[keyOf(x, y, z, axis)] = nil end
                end
            end
            for i = 1, #things do
                local t = things[i]
                if t.z == z and floor(t.x / 8) == cx and floor(t.y / 8) == cy then cells[t.key] = nil end
            end
            for ny = cy - 1, cy + 1 do
                for nx = cx - 1, cx + 1 do
                    local c = Store.chunk(nx, ny, z)
                    if c then
                        if nx == cx and ny == cy then forget(c) else Floor.rehang(c, cx, cy) end
                    end
                end
            end
        end
    end
    if not any then return end
    loading = max(loading, 20)
end

-- Marks of a chunk that lie partly in the chunk (cx, cy) are hung up again.
function Floor.rehang(c, cx, cy)
    for pass = 1, 2 do
        local list = pass == 1 and c.marks or c.pools
        for i = 1, #list do
            local m = list[i]
            local x, y = m.midX or m.x, m.midY or m.y
            m.planned = nil
            if m.hung and not m.gone and x > cx * 8 - 2 and x < cx * 8 + 10 and y > cy * 8 - 2 and y < cy * 8 + 10 then
                Floor.takeDown(m)
                Floor.add(m)
            end
        end
    end
end

-- A floor that was built or torn up since: its object is another one now. Looks at one tile of the chunk at a time.
function Floor.check(c)
    if c.pending then
        -- some were laid while this part of the map was not there
        c.pending = nil
        for pass = 1, 2 do
            local list = pass == 1 and c.marks or c.pools
            for i = 1, #list do
                local m = list[i]
                if not m.hung and not m.gone and not m.isLive and RB.now >= m.born then Floor.add(m) end
            end
        end
    end
    local n = #c.marks
    if n == 0 then return end
    c.checked = (c.checked or 0) % n + 1
    local m = c.marks[c.checked]
    if not m or m.gone or not m.hung or #m.hung == 0 then return end
    local p = m.hung[1]
    local cell = p.cell
    if not cell then return end
    if cell.axis and cell.axis > 2 then return end     -- see Floor.watch
    local square = getCell():getGridSquare(cell.x, cell.y, cell.z)
    if square and (cell.axis and square:getWall(cell.axis == 2) or not cell.axis and floorObject(square)) ~= cell.object then
        cells[keyOf(cell.x, cell.y, cell.z, cell.axis)] = nil
        Floor.takeDown(m)
        Floor.add(m)
    end
end

function Floor.expectLoading() loading = 120 end

function Floor.reset()
    cells, queue, first, last, loading, coming, things, turn = {}, {}, 1, 0, 0, {}, {}, 0
    warming = -1
    Floor.count = 0
end
