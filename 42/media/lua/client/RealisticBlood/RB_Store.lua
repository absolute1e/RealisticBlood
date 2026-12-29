-- All blood that lies somewhere, sorted by map chunk (8 x 8 tiles of one floor). Only chunks on the screen are
-- looked at, and one whose blood does not change just keeps its finished list of images.
require "RealisticBlood/RB_Path"

local RB = RealisticBlood
local Store = {}
RB.Store = Store

local floor, abs = math.floor, math.abs

local chunks = {}
-- In the order of their making, to find the oldest. first: where the list begins; what is before has been removed.
local marks = { first = 1, last = 0, n = 0 }
local pools = { first = 1, last = 0, n = 0 }
local live = {}     -- blood that changes with every frame: it spreads, runs down or grows

Store.live = function() return live end
-- For the debug counter, since the game was loaded.
Store.made, Store.madePools, Store.trimmed = 0, 0, 0
function Store.count(isPool) return (isPool and pools or marks).n end

local function keyOf(cx, cy, z) return ((z + 32) * 262144 + cy) * 262144 + cx end

function Store.chunk(cx, cy, z) return chunks[keyOf(cx, cy, z)] end

local function chunkAt(x, y, z)
    local cx, cy = floor(x / 8), floor(y / 8)
    local key = keyOf(cx, cy, z)
    local c = chunks[key]
    if not c then
        c = { cx = cx, cy = cy, z = z, marks = {}, pools = {}, version = 1, views = {}, dead = 0 }
        chunks[key] = c
    end
    return c
end

-- The images of this chunk have to be put together again.
function Store.changed(c)
    c.version = c.version + 1
end

function Store.countOnTile(m, by)
    local tile = m.tile
    if m.kept then return end
    if not m.small and not m.axis then return end
    local field = m.axis == 1 and "east" or m.axis == 2 and "south" or "marks"
    tile[field] = tile[field] + by
end

-- Takes a mark or puddle away for good.
function Store.remove(m)
    if m.gone then return end
    m.gone = true
    if m.hung then RB.Floor.takeDown(m) end
    if m.steps then RB.Floor.dropSteps(m) end
    if m.onGrass then m.chunk.onGrass = m.chunk.onGrass - 1 end
    local list = m.isPool and pools or marks
    list.n = list.n - 1
    if not m.isPool then Store.countOnTile(m, -1) end
    m.chunk.dead = m.chunk.dead + 1
    Store.changed(m.chunk)
    -- no run without the drop or the splash it came out of
    for i = 1, m.runs and #m.runs or 0 do Store.remove(m.runs[i]) end
end

-- Makes room for some new marks: the oldest go, small ones before large ones, and only where they are not on the screen.
local function trim(list, limit)
    local over = list.n - limit + 60
    for pass = 1, 2 do
        for i = list.first, list.last do
            if over <= 0 then break end
            local m = list[i]
            if m and not m.gone and (pass == 2 or m.small) and (m.chunk.seenAt or -100) < RB.now - 2 then
                over = over - 1
                Store.trimmed = Store.trimmed + 1
                Store.remove(m)
            end
        end
    end
    while list.first <= list.last and (not list[list.first] or list[list.first].gone) do
        list[list.first] = nil
        list.first = list.first + 1
    end
end

-- Closes the gaps in a chunk's lists.
local function close(list)
    local n, count = 0, #list
    for i = 1, count do
        if not list[i].gone then
            n = n + 1
            list[n] = list[i]
        end
    end
    for i = count, n + 1, -1 do list[i] = nil end
end
function Store.tidy(c)
    if c.dead == 0 then return end
    c.dead = 0
    close(c.marks)
    close(c.pools)
end

-- m: x, y, tile. isPool, axis (marks on upright surfaces), small. still: it never changes from frame to frame, the floor takes it at once.
function Store.add(m, still)
    local c = chunkAt(m.x, m.y, m.tile.z)
    if c.dead > 12 then Store.tidy(c) end
    m.chunk, m.isLive, m.madeAt = c, not still, RB.now
    local own = m.isPool and c.pools or c.marks
    own[#own + 1] = m
    local list = m.isPool and pools or marks
    list.last = list.last + 1
    list[list.last] = m
    list.n = list.n + 1
    if not still then live[#live + 1] = m end
    if m.isPool then Store.madePools = Store.madePools + 1 else Store.made = Store.made + 1 end
    if not m.isPool then Store.countOnTile(m, 1) end
    local limit = m.isPool and RB.MOST_POOLS or RB.MOST_MARKS
    if list.n > limit and list.n % 20 == 0 then trim(list, limit) end
    return m
end

-- Draws a mark for some frames until the lists of its chunk have it.
function Store.wake(m) live[#live + 1] = m end

-- A mark on the same tile and the same side of it that new blood can melt into.
function Store.partner(tile, axis, x, y, z, small)
    local c = Store.chunk(floor(tile.x / 8), floor(tile.y / 8), tile.z)
    if not c then return nil end
    local best, bestD = nil, 9
    for i = 1, #c.marks do
        local m = c.marks[i]
        if m.tile == tile and m.axis == axis and m.small == small and not m.gone and m.kind ~= "run" and m.kind ~= "trail" and m.kind ~= "flesh" then
            local d = abs(m.x - x) + abs(m.y - y) + (axis and abs(m.z - z) * 2 or 0)
            if d < bestD then best, bestD = m, d end
        end
    end
    return best
end

-- Puddles whose middle is at most reach tiles away. The list is used again by the next call.
local found = {}
function Store.poolsNear(x, y, z, reach)
    for i = #found, 1, -1 do found[i] = nil end
    for cy = floor((y - reach) / 8), floor((y + reach) / 8) do
        for cx = floor((x - reach) / 8), floor((x + reach) / 8) do
            local c = Store.chunk(cx, cy, z)
            if c then
                for i = 1, #c.pools do
                    local p = c.pools[i]
                    if not p.gone and abs(p.midX - x) < reach and abs(p.midY - y) < reach then found[#found + 1] = p end
                end
            end
        end
    end
    return found
end

-- Calls act(m) for everything, oldest first. For saving only.
function Store.each(isPool, act)
    local list = isPool and pools or marks
    for i = list.first, list.last do
        local m = list[i]
        if m and not m.gone then act(m) end
    end
end

function Store.reset()
    chunks, live = {}, {}
    Store.made, Store.madePools, Store.trimmed = 0, 0, 0
    marks, pools = { first = 1, last = 0, n = 0 }, { first = 1, last = 0, n = 0 }
end
