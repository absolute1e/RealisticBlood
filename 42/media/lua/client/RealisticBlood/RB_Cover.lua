-- Things that hide flying blood although the game does not say so.
--
-- The game draws many objects after everything solid, and with the depth buffer locked (IsoSprite: glDepthMask(false) while renderTranslucentOnly): whatever has
-- "Translucent" in its tileGeometry.txt (radio towers, street lamps, fences, tables, counters, curtains ...), windows, glass doors, and plants that move in the wind.
-- They are hidden by what is in front of them, but nothing that is drawn later knows of them. Blood in the air comes last of all, and so it lay over them.
-- Here the depth of such an object is put in just before the blood: its own picture is drawn once more with the colours locked, only the depth is written, and only where
-- the picture is there, so blood is seen through a lattice. It is done where blood is on the screen and lies behind the object, and nowhere else.
-- A quad has one depth, but an upright thing comes nearer to the camera the higher it is. So where blood is close, the picture is cut into cells of 64 x 48 pixels, each with
-- its own depth. If all the blood is well behind it, one quad will do.
require "RealisticBlood/RB_Shapes"

local RB = RealisticBlood
local Cover = {}
RB.Cover = Cover

local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local WIDE, HIGH = 64, 48       -- of a cell, in pixels of the world map
local LEVELS = 7                -- a tower is so many floors high
local KEEP = 3                  -- seconds until the objects around a wound are looked for again
local SEEN = 0.55               -- what the game shows fainter than this, because the player would be hidden, hides no blood
local MOST = 60                 -- cells in a frame
local NEAR = 0.15               -- blood so close to the middle of an object counts as in front of it
local LOW = 40                  -- pixels: grass and other things lower than this hide nothing that counts

---------------------------------------------------------------- which objects

local kinds = {}                -- by the name of a sprite: whether its tile is marked translucent
local books = nil               -- the lists of the game and of mods that say so

local function marked(name)
    local known = kinds[name]
    if known ~= nil then return known end
    known = false
    local set, id = string.match(name, "^(.*)_(%d+)$")
    if set then
        id = tonumber(id)
        local manager = TileGeometryManager.getInstance()
        if not books then
            books = {}
            local ids = manager:getModIDs()
            for i = 0, ids:size() - 1 do books[#books + 1] = ids:get(i) end
        end
        for i = 1, #books do
            local fine, value = pcall(function() return manager:getTileProperty(books[i], set, id % 8, floor(id / 8), "Translucent") end)
            if fine and value ~= nil and string.lower(tostring(value)) == "true" then known = true end
        end
    end
    kinds[name] = known
    return known
end

-- Stairs go up a third of a floor on each of their tiles. By the type of the object: how high its lower end is.
local STAIRS_W = { [IsoObjectType.stairsBW] = 0, [IsoObjectType.stairsMW] = 1 / 3, [IsoObjectType.stairsTW] = 2 / 3 }
local STAIRS_N = { [IsoObjectType.stairsBN] = 0, [IsoObjectType.stairsMN] = 1 / 3, [IsoObjectType.stairsTN] = 2 / 3 }

-- How an object stands on its tile: "middle", "edge" (on the west or north side), "south", "east", "stairsW", "stairsN" (and the height of the lower end), or nil if it
-- hides nothing or has a depth of its own.
local function standing(object, sprite, props)
    -- trees write their depth; rugs, leaves and pictures on walls have nothing behind them
    if instanceof(object, "IsoTree") or instanceof(object, "IsoFire") or instanceof(object, "IsoWorldInventoryObject") then return nil end
    if props:has(IsoFlagType.solidfloor) or props:has(IsoFlagType.WallOverlay) or props:has(IsoFlagType.FloorOverlay) or props:get("MoveType") == "FloorRug" then return nil end
    local name = sprite:getName()
    local window, door = instanceof(object, "IsoWindow"), instanceof(object, "IsoDoor")
    if not (window or object:getWindRenderEffects() ~= nil or name and marked(name) or door and props:has("doorTrans")) then return nil end      -- a property by name, not a flag
    local kind = object:getType()
    if kind == IsoObjectType.curtainS then return "south" elseif kind == IsoObjectType.curtainE then return "east" end
    local west, north = STAIRS_W[kind], STAIRS_N[kind]
    if west or north then return west and "stairsW" or "stairsN", west or north end
    if window or door or kind == IsoObjectType.curtainN or kind == IsoObjectType.curtainW then return "edge" end
    for _, f in ipairs({ "collideN", "collideW", "HoppableN", "HoppableW", "TallHoppableN", "TallHoppableW", "WindowN", "WindowW", "cutN", "cutW" }) do
        if props:has(IsoFlagType[f]) then return "edge" end
    end
    return "middle"
end

-- The row an object stands in at this place of the screen: x + y of the point of the map under it.
local function rowOf(e, px, py)
    if e.how == "middle" then
        local row = e.x + e.y + 1
        -- the rear half of the top of a table or a cupboard is further away
        return e.top and max(row - 1, min(row, py / 32 + 6 * e.top)) or row
    end
    -- the slope of stairs: the point of it that is seen here
    if e.how == "stairsW" then return (py + px / 2 + 192 * e.z + 64 * (e.x + 1)) / 64 - px / 64 end
    if e.how == "stairsN" then return (py - px / 2 + 192 * e.z + 64 * (e.y + 1)) / 64 + px / 64 end
    if e.how == "south" then return 2 * (e.y + 1) + px / 64 end
    if e.how == "east" then return 2 * (e.x + 1) - px / 64 end
    -- the west side is the left half of the picture, the north side the right one
    if px < (e.x - e.y) * 64 then return 2 * e.x - px / 64 end
    return 2 * e.y + px / 64
end

local function look(object, x, y, z, list)
    local sprite, props = object:getSprite(), object:getProperties()
    if not sprite or not props then return end
    local how, up = standing(object, sprite, props)
    if not how then return end
    local texture = sprite:getTextureForCurrentFrame(object:getForwardIsoDirection())
    if not texture or not texture:isReady() then return end
    -- the same place the game gives the sprite (IsoSprite.prepareToRenderSprite, performRenderFrame)
    local k = texture:getWidthOrig() == 64 and 2 or 1
    if texture:getHeight() * k < LOW then return end
    local e = { object = object, how = how, texture = texture, x = x, y = y, z = z + (up or 0), w = texture:getWidth() * k, h = texture:getHeight() * k }
    local top = object:getSurfaceOffsetNoTable()
    if how == "middle" and top > 0 then e.top = z + top / 96 end
    e.left = (x - y) * 64 - object:getOffsetX() + texture:getOffsetX() * k
    e.top = (x + y) * 32 - z * 192 - object:getOffsetY() - object:getRenderYOffset() * 2 + texture:getOffsetY() * k
    e.u, e.v = texture:getXStart(), texture:getYStart()
    e.du, e.dv = (texture:getXEnd() - e.u) / e.w, (texture:getYEnd() - e.v) / e.h
    e.right, e.bottom = e.left + e.w, e.top + e.h
    e.r0, e.r1, e.c0, e.c1 = floor(e.top / HIGH), floor((e.bottom - 1) / HIGH), floor(e.left / WIDE), floor((e.right - 1) / WIDE)
    -- the row of its middle, and the smallest and largest one
    e.px, e.py = (e.left + e.right) / 2, (e.top + e.bottom) / 2
    e.row = rowOf(e, e.px, e.py)
    local a, b = rowOf(e, e.left, e.py), rowOf(e, e.right, e.py)
    e.least, e.most = min(e.row, min(a, b)), max(e.row, max(a, b))
    if how == "stairsW" or how == "stairsN" then e.slope, e.most = true, x + y + 2 end
    list[#list + 1] = e
end

-- The things of one tile, shared by all wounds around it.
local tiles, noted = {}, 0
local NONE = {}

local function thingsOf(cell, x, y, z, roofed)
    local key = (z * 1048576 + y) * 1048576 + x
    local t = tiles[key]
    if t and RB.now - t.at < KEEP and t.at <= RB.now then return t end
    if noted > 6000 then tiles, noted = {}, 0 end
    if not t then noted = noted + 1 end
    t = NONE
    local square = cell:getGridSquare(x, y, z)
    -- the upper floors of a house are not drawn when the player is close to it, and otherwise its walls hide what is inside
    if square and not (roofed and square:getBuilding()) then
        local objects = square:getObjects()
        local n = objects:size()
        if n > 1 or z > 0 and n > 0 then
            t = {}
            for i = 0, n - 1 do look(objects:get(i), x, y, z, t) end
        end
    end
    if #t == 0 then t = { at = RB.now } else t.at = RB.now end
    tiles[key] = t
    return t
end


-- One floor of the tiles whose objects can reach over blood that starts at this tile. An object of the floor above does so six rows further down: 192 pixels, 32 for a row.
local function scan(home, level, list)
    local cell, z = getCell(), home.z + level
    local rows = home.x + home.y
    for row = max(rows - 4, rows + 6 * level - 10), rows + 6 * level + 9 do
        for d = home.x - home.y - 4, home.x - home.y + 4 do
            if (row + d) % 2 == 0 then
                local x, y = (row + d) / 2, (row - d) / 2
                local things = thingsOf(cell, x, y, z, level > 0)
                for i = 1, #things do list[#list + 1] = things[i] end
            end
        end
    end
end

local homes, known = {}, 0      -- by the tile a wound was on

local function around(home)
    local h = homes[home]
    if not h or RB.now - h.at > KEEP or h.at > RB.now then
        if known > 60 then homes, known = {}, 0 end
        if not homes[home] then known = known + 1 end
        h = { at = RB.now, level = 0, list = {} }
        homes[home] = h
        scan(home, 0, h.list)
    elseif h.level < LEVELS and home.outside then
        -- two floors in each frame; under a roof there is nothing to look for above
        for level = h.level + 1, min(LEVELS, h.level + 2) do scan(home, level, h.list) end
        h.level = h.level + 2
    end
    return h.list
end

---------------------------------------------------------------- where blood is on the screen

local screenLeft, screenRight, screenTop, screenBottom, rearmost = 0, 0, 0, 0, 0     -- the bounds of all blood of the frame
local rows, stamp = {}, 0       -- cell -> the furthest and the nearest blood in it, as x + y on the map; and the frame that is from

local function keyOf(c, r) return c * 100000 + r end

local things, count = {}, 0     -- what may hide blood in this frame
local told = false

local function complain(what)
    if told then return end
    told = true
    print("[RB] what hides flying blood could not be drawn: " .. tostring(what))
end

local function gather(list)
    local last = nil
    for i = 1, #list do
        local home = list[i].home
        if home and home ~= last and home.coverAt ~= stamp then
            last, home.coverAt = home, stamp
            local found = around(home)
            for k = 1, #found do
                local e = found[k]
                if e.at ~= stamp then
                    e.at, count = stamp, count + 1
                    things[count] = e
                end
            end
        end
    end
end

-- Before the blood of a frame is worked out. list: the particles, for the tiles they come from; nil if nothing is to hide them.
function Cover.begin(list)
    stamp, count = stamp + 1, 0
    screenLeft, screenRight, screenTop, screenBottom, rearmost = 1e9, -1e9, 1e9, -1e9, 1e9
    if not list then return end
    local fine, why = pcall(gather, list)
    if not fine then complain(why) end
end

-- A picture of blood with its middle at (cx, cy) in pixels of the world map, so far to both sides, at a depth of so many rows.
function Cover.blood(cx, cy, w, h, row)
    if count == 0 then return end
    local left, right, top, bottom = cx - w, cx + w, cy - h, cy + h
    if left < screenLeft then screenLeft = left end
    if right > screenRight then screenRight = right end
    if top < screenTop then screenTop = top end
    if bottom > screenBottom then screenBottom = bottom end
    if row < rearmost then rearmost = row end
    for r = floor(top / HIGH), floor(bottom / HIGH) do
        for c = floor(left / WIDE), floor(right / WIDE) do
            local key = c * 100000 + r
            local e = rows[key]
            if not e then
                e = { at = 0, row = 0, most = 0 }
                rows[key] = e
            end
            if e.at ~= stamp then e.at, e.row, e.most = stamp, row, row
            elseif row < e.row then e.row = row
            elseif row > e.most then e.most = row end
        end
    end
end

---------------------------------------------------------------- putting in the depth

-- put(texture, x, y, z, left, top, right, bottom, u1, v1, u2, v2): draws a part of a picture at the depth of a point of the map. open: comes before the first of them.
local opened = false
local function lay(e, player, left, open, put)
    local r0, r1, c0, c1 = e.r0, e.r1, e.c0, e.c1
    local far, most = nil, 0
    for r = r0, r1 do
        for c = c0, c1 do
            local b = rows[keyOf(c, r)]
            if b and b.at == stamp then
                if not far or b.row < far then far = b.row end
                if b.most > most then most = b.most end
            end
        end
    end
    if not far or far >= e.most - NEAR or e.object:getAlpha(player) < SEEN then return 0 end
    if not opened then
        opened = true
        open()
    end
    local right, bottom, px, py, row = e.right, e.bottom, e.px, e.py, e.row
    if not e.slope and most < e.least - 0.5 - e.h / 256 then
        put(e.texture, (row + px / 64) / 2, (row - px / 64) / 2, (row * 32 - py) / 192, e.left, e.top, right, bottom, e.u, e.v, e.u + e.w * e.du, e.v + e.h * e.dv)
        return 1
    end
    local n = 0
    for r = r0, r1 do
        for c = c0, c1 do
            local b = rows[keyOf(c, r)]
            if b and b.at == stamp and n < left then
                local x1, y1, x2, y2 = max(e.left, c * WIDE), max(e.top, r * HIGH), min(right, (c + 1) * WIDE), min(bottom, (r + 1) * HIGH)
                px, py = (x1 + x2) / 2, (y1 + y2) / 2
                row = rowOf(e, px, py)
                if b.row < row - NEAR then
                    n = n + 1
                    put(e.texture, (row + px / 64) / 2, (row - px / 64) / 2, (row * 32 - py) / 192, x1, y1, x2, y2,
                        e.u + (x1 - e.left) * e.du, e.v + (y1 - e.top) * e.dv, e.u + (x2 - e.left) * e.du, e.v + (y2 - e.top) * e.dv)
                end
            end
        end
    end
    return n
end

local function all(player, open, put)
    local n = 0
    for k = 1, count do
        local e = things[k]
        if e.left < screenRight and e.right > screenLeft and e.top < screenBottom and e.bottom > screenTop and rearmost < e.most - NEAR and n < MOST then
            n = n + lay(e, player, MOST - n, open, put)
        end
    end
    return n
end

-- After it was worked out and before it is drawn. Returns how many quads were drawn.
-- Whatever goes wrong with an object of some mod, the colours are given free again: otherwise the screen would stay dark.
function Cover.draw(player, open, put, close)
    if count == 0 then return 0 end
    opened = false
    local fine, n = pcall(all, player, open, put)
    if opened then close() end
    if fine then return n end
    complain(n)
    return 0
end

function Cover.reset()
    homes, known, tiles, noted, rows, things, count = {}, 0, {}, 0, {}, {}, 0
    told, books, kinds = false, nil, {}
end

return Cover
