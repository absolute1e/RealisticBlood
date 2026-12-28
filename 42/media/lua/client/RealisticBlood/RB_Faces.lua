-- Blood on upright surfaces: walls, doors, windows, fences, furniture, tree trunks. What hits them leaves an
-- uneven splash; drops gather in it and creep down. Most dry up half way, some come to the floor. They are the runs of test G.
-- h is always the end of a flight (RB_Path) with what = "face".
require "RealisticBlood/RB_Pools"

local RB = RealisticBlood
local Shapes, Store = RB.Shapes, RB.Store
local Faces = {}
RB.Faces = Faces

local min, max, floor, abs, sqrt = math.min, math.max, math.floor, math.abs, math.sqrt
local PI = math.pi

local MOST_RUNNING = 30      -- at the same time

-- Two kinds of runs, both with the picture of test G (RB_run.png), drawn by the mod: they are only a pixel wide, and as a part of the wall, which the game keeps in whole
-- pixels, they would lose their shape. "run": short, as it was there. "trail": long, comes to the foot of the wall, put together from up to three pieces: see tall.
local LOOKS = 8
local GOAL, ON = 0.03, 0.06  -- the field across of a long one: it ends on this floor, or goes on at the next one down
local tall                   -- function
local FURTHEST = 0.55        -- floor levels, for a short one
local function isShort(m) return m.kind == "run" end
Faces.isShort = isShort
-- the blood fills some 0.4 of the picture
local function thickOf(m) return m.along * 64 * 0.4 end

local running = 0
Faces.running = function() return running end

-- (du, dz): shift along the face and up.
local function newMark(h, kind, look, along, across, small, du, dz, angle, born)
    local bottom = h.bottom
    local z = max(bottom + 0.02, min(h.z + dz, h.top - 0.02))
    local m = {
        kind = kind, look = look, tile = h.tile, axis = h.axis, x = h.axis == 1 and h.x or h.x + du, y = h.axis == 1 and h.y + du or h.y, z = z,
        bottom = bottom, top = h.top, from = h.from, to = h.to, wall = h.wall, rough = h.rough, hang = h.hang, drip = h.drip,
        along = along, across = across, small = small, angle = angle or RB.rnd(-PI, PI), flip = RB.chance(0.5) and 1 or -1,
        born = born, alpha = h.rough and 0.85 or 1,
    }
    RB.setTimes(m, small)
    m.appear = RB.rnd(0.03, 0.06)      -- blood that hits a wall is there at once
    return m
end

-- The tile on the other side of a wall.
local function behind(tile, axis) return RB.tile(tile.x - (axis == 1 and 1 or 0), tile.y - (axis == 1 and 0 or 1), tile.z) end

-- Where a run that starts at the place u along a wall and at height z ends: the foot of the wall or the frame of an empty window. Second:
-- true for a frame. Nil if there is no wall at this place, only air.
local function endOf(tile, axis, u, z)
    local edge = RB.edge(tile, behind(tile, axis))
    if not edge or edge.mesh then return nil end
    if z > tile.z + min(1, edge.top) then return nil end
    if edge.hole == "open" and not RB.besideHole(u - (axis == 1 and tile.y or tile.x)) then
        if z - tile.z >= RB.HOLE_HIGH then return tile.z + RB.HOLE_HIGH + 0.02, true end
        if z - tile.z > RB.HOLE_LOW then return nil end
    end
    return tile.z, false
end

---------------------------------------------------------------- the lanes of the runs
-- Every run has a lane of its own from its beginning to its end, as wide as its blot. No other run comes into it, whatever shot it is from, so there is always some
-- wall between two of them. All in pixels of the map.

local function across(m) return (m.x - m.y) * 64 end
local function height(m, z) return (m.x + m.y) * 32 - z * 192 end
local function halfOf(m) return isShort(m) and 1.6 or 3.3 end      -- of the widest place: its blot and the drop in front
local WALL_SEEN = 3        -- between two runs
local OVER = 4             -- between the end of one and the beginning of another below it

local near, nears = {}, 0          -- runs around a place, or single drops
local drops, dropCount = {}, 0
-- Finds them, between two heights. kind: "trail" for all runs, "spot" for drops.
local function gather(x, y, low, high, kind)
    nears = 0
    local also = kind == "trail" and "run" or kind
    for z = floor(low), floor(high) do
        for cy = floor((y - 1) / 8), floor((y + 1) / 8) do
            for cx = floor((x - 1) / 8), floor((x + 1) / 8) do
                local c = Store.chunk(cx, cy, z)
                local marks = c and c.marks
                for i = 1, marks and #marks or 0 do
                    local m = marks[i]
                    if (m.kind == kind or m.kind == also) and m.axis and not m.gone and abs(m.x - x) + abs(m.y - y) < 1.2 then
                        nears = nears + 1
                        near[nears] = m
                    end
                end
            end
        end
    end
end

-- How far a run could go down from this place until it meets another one. 0: the place is taken. more: how much wider than needed the gap has to be.
local function freeBelow(sx, top, long, half, more, me)
    for i = 1, nears do
        local m = near[i]
        if m ~= me and abs(across(m) - sx) < (halfOf(m) + half + WALL_SEEN) * more then
            local above, below = height(m, m.z), height(m, m.final or m.bottom)
            if below + OVER > top and above - OVER < top + long then
                if above - OVER <= top then return 0 end
                long = above - OVER - top
            end
        end
    end
    return long
end

-- Where the picture of a drop reaches: half its width and height.
local function spotBox(m)
    local s, c = abs(math.sin(m.angle)), abs(math.cos(m.angle))
    local tail = m.look >= 8 and m.look < 16 or m.look >= 20
    local thick = m.across * (tail and 0.35 or 0.85)
    return (m.along * 0.9 * c + thick * s) * 64, (m.along * 0.9 * s + thick * c) * 192 / Shapes.METRES
end

-- True if a run would go through a single drop on its way.
local function overDrop(sx, top, long, own)
    for i = 1, dropCount do
        local m = drops[i]
        if m ~= own then
            local wide, high = spotBox(m)
            local d = height(m, m.z) - top
            if abs(across(m) - sx) < wide + 1 and d + high > 3 and d - high < long then return true end
        end
    end
    return false
end

-- True if a run here would stand in a row with others at even distances, like the teeth of a comb.
local EVEN, ROW = 1.3, 32      -- how much two gaps side by side have to differ; wider ones do not matter
local function comb(sx, top, long)
    local l1, l2, r1, r2 = 999, 999, 999, 999        -- the two nearest on each side
    for i = 1, nears do
        local m = near[i]
        if height(m, m.final or m.bottom) > top and height(m, m.z) < top + long then
            local d = across(m) - sx
            if d < 0 then
                d = -d
                if d < l1 then l1, l2 = d, l1 elseif d < l2 then l2 = d end
            elseif d < r1 then r1, r2 = d, r1 elseif d < r2 then r2 = d end
        end
    end
    local function even(a, b) return a < ROW and b < ROW and max(a, b) < EVEN * min(a, b) end
    return even(l1, r1) or even(l1, l2 - l1) or even(r1, r2 - r1)
end

-- Gives a new run a look that none of its neighbours has. Nil if one of them is much the same: as thick, or as long.
local function pickLook(m, sx)
    local short = isShort(m)
    local count = LOOKS
    local k = ZombRand(count)
    for _ = 1, count do
        m.look = k
        local same = false
        for i = 1, nears do
            local o = near[i]
            if isShort(o) == short then
                local d = abs(across(o) - sx)
                if d < 60 and o.look == k then same = true end
                if d < 26 then
                    if short and abs((o.z - o.bottom) - (m.z - m.bottom)) * 192 < 5 or abs(thickOf(o) - thickOf(m)) < 0.03 then same = true end
                end
            end
        end
        if not same then return k end
        k = (k + 3) % count
    end
    return nil
end

-- Where a run ends if it goes on past the edge of an upper floor.
local function lastOf(tile, axis, u, bottom, hang)
    while not hang and bottom == tile.z and not tile.solid and not tile.stairs do
        tile = RB.tile(tile.x, tile.y, tile.z - 1)
        local b, h = endOf(tile, axis, u, bottom - 0.01)
        if not b then break end
        bottom, hang = b, h
    end
    return bottom
end

---------------------------------------------------------------- runs through single drops
-- A run may go through a drop that dries on the wall, but two layers of blood would be a dark spot: where the run is, the drop is left out.

local function lengthOf(r) return height(r, r.bottom) - height(r, r.z) end

local function link(r, spot)
    local wide, high = spotBox(spot)
    if abs(across(r) - across(spot)) > wide + 1 or r.own == spot then return end
    local top, middle = height(r, r.z), height(spot, spot.z)
    local at = min(middle + high - top, lengthOf(r))      -- it has to be past the drop, or at its end
    if at < 3 or top + lengthOf(r) < middle - high + 3 then return end
    spot.cuts = spot.cuts or {}
    spot.cuts[#spot.cuts + 1] = { run = r, at = at }
    if r.run and r.len * 192 < at then
        r.meets = r.meets or {}
        r.meets[#r.meets + 1] = spot
        return
    end
    return true
end

-- A drop that comes down on a run lands beside it, if that is only some pixels away.
local ASIDE = 12
local function stepAside(spot)
    if not spot.wall then return end
    local wide, high = spotBox(spot)
    local from, y = across(spot), height(spot, spot.z)
    local sx = from
    for _ = 1, 3 do
        local hit = nil
        for i = 1, nears do
            local r = near[i]
            if abs(across(r) - sx) < wide + 1.5 and height(r, r.z) < y + high and height(r, r.bottom) > y - high then hit = r end
        end
        if not hit then
            if sx == from then return end
            local d = (sx - from) / 64
            local x, y2 = spot.x + (spot.axis == 2 and d or 0), spot.y - (spot.axis == 1 and d or 0)
            local tile, axis = Shapes.wallAt(spot.tile, spot.axis, spot.x, spot.y, spot.axis == 1 and y2 or x)
            if tile and axis == spot.axis then spot.x, spot.y = x, y2 end
            return
        end
        local at = across(hit)
        sx = at + (from < at and -1 or 1) * (wide + 2)
        if abs(sx - from) > ASIDE then return end
    end
end

local function build(m)
    local pieces = Shapes.onWall(m.tile, m.axis, m.x, m.y, m.z, m.along, m.across, m.angle, m.flip, m)
    for i = 1, m.cuts and #m.cuts or 0 do
        local c = m.cuts[i]
        local r = c.run
        if not r.gone and (not r.run or r.len * 192 >= c.at - 0.01) then
            local sx, top, half = across(r), height(r, r.z), thickOf(r) * 0.4
            local whole, tiles = pieces.whole, pieces.tiles
            pieces = Shapes.without(pieces, sx - half, sx + half, top, top + lengthOf(r))
            if whole then pieces.whole, pieces.tiles = Shapes.without(whole, sx - half, sx + half, top, top + lengthOf(r)), tiles end
        end
    end
    for i = 1, #pieces do pieces[i].mark = m end
    for i = 1, pieces.whole and #pieces.whole or 0 do pieces.whole[i].mark = m end
    return pieces
end

local function cutAgain(spot)
    if spot.gone or not spot.pieces then return end
    spot.pieces = build(spot)
    Store.changed(spot.chunk)
end

---------------------------------------------------------------- new runs

-- A run and what it came out of, a drop or a splash, live equally long: the drop does not vanish as others of its size do, and what takes one away takes both.
local function belongsTo(m, source)
    if not source or source.gone then return end
    m.source = source
    source.runs = source.runs or {}
    source.runs[#source.runs + 1] = m
    if source.small and not source.kept then
        -- it does not count as one of the many small marks any more, or new drops would find less room
        if source.chunk then Store.countOnTile(source, -1) end
        source.kept = true
    end
end

local function startRun(m, volume, delay, source)
    belongsTo(m, source)
    m.volume, m.len, m.run, m.wait0, m.wait1, m.seed, m.appear, m.way = volume, 0, true, delay, delay, RB.rnd(0, 100), 0.01, 0
    m.final = m.final or m.bottom
    running = running + 1
    Store.add(m)
    gather(m.x, m.y, m.bottom - 1, m.z + 1, "spot")
    for i = 1, nears do
        if link(m, near[i]) then cutAgain(near[i]) end
    end
    return m
end

-- A run below a splash or a drop. place(try) gives how far beside and above the middle it begins, in tiles and levels. delay: how long the drop gathers. long: it wants to
-- come to the foot of the wall. If there is no free lane for that near by it gets a short one, and if there is none for that either, nothing.
-- Looks at some places in a frame and goes on in the next one: from is the number of the first. Returns the number to go on with, nil if it is done.
local TRIES, IN_A_FRAME = 26, 6
local function addRun(h, volume, delay, place, born, long, own, from, source)
    if running >= MOST_RUNNING then return end
    if from > 7 then long = false end
    gather(h.x, h.y, h.bottom - 1, h.z + 1, "spot")
    near, drops, dropCount = drops, near, nears
    gather(h.x, h.y, h.bottom - 3, h.z + 3, "trail")
    for try = from, min(TRIES, from + IN_A_FRAME - 1) do
        if try == 8 then long = false end
        local du, dz = place(try)
        local m = newMark(h, "trail", 0, RB.rnd(0.022, 0.034), GOAL, false, du, dz, 0, born)
        local ok = true
        if m.wall then
            -- it may have come to the next tile, where the wall can have a window, or around a corner
            local tile, axis, x, y = Shapes.wallAt(h.tile, h.axis, h.x, h.y, h.axis == 1 and m.y or m.x)
            ok = tile ~= nil
            if ok then
                m.tile, m.axis, m.x, m.y = tile, axis, x, y
                m.bottom, m.hang = endOf(tile, axis, axis == 1 and y or x, m.z)
                ok = m.bottom ~= nil
                if ok then m.final = lastOf(tile, axis, axis == 1 and y or x, m.bottom, m.hang) end
            end
        else
            local field = m.axis == 1 and "y" or "x"
            if m.from then m[field] = max(m.from + 0.04, m[field]) end
            if m.to then m[field] = min(m.to - 0.04, m[field]) end
            m.final = m.bottom
        end
        if ok and m.z - m.bottom > 0.02 then
            local sx, top = across(m), height(m, m.z)
            local whole = long and height(m, m.final) - top or height(m, m.bottom) - top - 5
            local room = whole > 0 and freeBelow(sx, top, whole, long and 3.3 or 1.6, try < 5 and RB.rnd(1, 2.2) or 1) or 0
            if room > 0 and (not long or room >= whole) then
                local length = whole
                if not long then
                    m.kind, m.along, m.across = "run", RB.rnd(0.022, 0.034), 0
                    length = min(room, min(FURTHEST, (volume - 0.004) / (m.rough and 0.45 or 0.28)) * 192)
                    m.bottom = m.z - length / 192
                    m.final = m.bottom
                end
                local look = length > 9 and pickLook(m, sx)
                -- only a long one goes through a drop, and only if there is no other way
                if look and not comb(sx, top, length) and (long and try == 7 or not overDrop(sx, top, length, own)) then
                    m.look, m.own = look, own
                    if long and m.final < m.bottom - 0.01 then m.across = ON end
                    startRun(m, volume, delay, source)
                    return
                end
            end
        end
    end
    if from + IN_A_FRAME <= TRIES then return from + IN_A_FRAME end
end

-- A run looks for its lane when all drops of its shot are on the wall, so that it can go around them; one in a frame at most.
local SETTLED = 0.6      -- seconds
local waiting = {}
-- source: the splash or the drop it comes out of. own: the same if it is a drop.
local function later(h, volume, delay, place, born, long, own, source)
    if #waiting >= 40 then return end
    -- it counts as blood on this side of the tile from now on: Drops.melt looks at that
    local side = h.axis == 1 and "east" or "south"
    if own then h.tile[side] = h.tile[side] + 1 end
    local at = {}
    for k, v in pairs(h) do at[k] = v end
    waiting[#waiting + 1] = { at = max(RB.now, born or 0) + SETTLED, h = at, volume = volume, delay = max(0, delay - SETTLED), place = place, born = born, long = long, own = own, source = own or source }
end

local function beginRuns()
    for i = 1, #waiting do
        local w = waiting[i]
        if RB.now >= w.at then
            local gone = w.source and (w.source.gone or w.source.leaving)
            w.from = not gone and addRun(w.h, w.volume, w.delay, w.place, w.born, w.long, w.own, w.from or 1, w.source) or nil
            if w.from then return end
            table.remove(waiting, i)
            local side = w.h.axis == 1 and "east" or "south"
            if w.own then w.h.tile[side] = w.h.tile[side] - 1 end
            return
        end
    end
end

-- The runs of a splash of this width: the more blood, the more of them, and most are short. A small one may have none.
local function runsBelow(h, size, born, splash)
    local much = max(0, min(1, (size - 0.36) / 0.34))
    local short = min(4, floor(0.45 + 3.2 * much + RB.rnd(0, 1)))
    local long = (RB.chance(0.1 + 0.5 * much) and 1 or 0) + (much > 0.4 and RB.chance(0.3 * much) and 1 or 0)
    local half = size / 2
    local function place(try)
        return RB.rnd(-0.72, 0.72) * half * min(1.1, 0.75 + try * 0.02), -RB.rnd(0, size * 0.06)
    end
    for i = 1, long + short do later(h, RB.rnd(0.03, 0.1) * min(1.4, size * 2.5), RB.rnd(0.6, 5), place, born, i <= long, nil, splash) end
end

-- For a run from a save of a version that did not write down what it came out of: the drop or splash right above its beginning. If that has vanished there, as drops did, it
-- gets a dry drop again.
local function findSource(m)
    local x, y = across(m), height(m, m.z)
    local best, least = nil, 1
    for _, kind in ipairs({ "spot", "wall" }) do
        gather(m.x, m.y, m.z - 1, m.z + 1, kind)
        for i = 1, nears do
            local s = near[i]
            local wide, high = s.along * 64, s.across * 192 / Shapes.METRES
            if kind == "spot" then wide, high = spotBox(s) end
            local dx, dy = abs(across(s) - x) / (wide + 2), abs(height(s, s.z) - y) / (high + 3)
            if max(dx, dy) < least then best, least = s, max(dx, dy) end
        end
        if best then return best end
    end
    local s = { kind = "spot", look = Shapes.STREAKS[floor(m.seed) % #Shapes.STREAKS + 1], tile = m.tile, axis = m.axis, x = m.x, y = m.y, z = m.z + 0.05, bottom = m.bottom, top = m.top, from = m.from, to = m.to,
        wall = m.wall, rough = m.rough, along = 0.14, across = 0.11, small = true, angle = -PI / 2, flip = 1, alpha = m.alpha, born = m.born - 5 }
    RB.setTimes(s, true)
    s.wash, s.appear = m.wash, 0.05
    return Store.add(s)
end

-- A mark from a save. Runs of older versions that were still on their way go on as new ones. source: for a run, what it came out of, if the save knows it.
function Faces.restore(m, source)
    if m.kind == "trail" then m.look = m.look % LOOKS end
    if m.run then
        if m.kind == "run" and m.across > 0 then m.kind, m.across = "trail", GOAL end
        m.look = m.look % LOOKS
        if m.wall and m.z - m.bottom < 0.02 then m.run = false end
    end
    if m.kind == "run" and not m.run then m.bottom = m.z - m.len end
    if (m.kind == "trail" or m.kind == "run") and m.run then
        -- how far it is on its way, from its length: see lengthAt
        local part = min(1, m.len / max(0.01, m.z - m.bottom))
        m.way, m.wait1 = isShort(m) and 1 - sqrt(1 - part) or (1.75 - sqrt(max(0, 3.0625 - 3 * part))) / 1.5, 1
    end
    if m.kind == "trail" or m.kind == "run" then
        if not source then
            -- the part on the floor below belongs to the same as the one above it
            gather(m.x, m.y, m.z - 0.5, m.z + 1.5, "trail")
            for i = 1, nears do
                if abs(near[i].x - m.x) + abs(near[i].y - m.y) < 0.002 and abs(near[i].bottom - m.z) < 0.002 then source = near[i].source end
            end
        end
        source = source or findSource(m)
        belongsTo(m, source)
        if source.kind == "spot" then m.own = source end
    end
    if m.kind == "trail" or m.kind == "run" or m.kind == "spot" then
        gather(m.x, m.y, m.z - 1, m.z + 1, m.kind == "spot" and "trail" or "spot")
        for i = 1, nears do
            if m.kind == "spot" then link(near[i], m) else link(m, near[i]) end
        end
    end
    return Store.add(m)
end

-- A single drop. volume: blood that may run down. angle: the way it flew over the face, nil if it was slow.
function Faces.drop(h, size, volume, angle)
    if RB.Drops.melt(h.tile, h.axis, h.x, h.y, h.z) then return end
    local look = Shapes.pick(Shapes.sheets.spot, angle and Shapes.STREAKS or Shapes.DROPS)
    local spot = newMark(h, "spot", look, size * (angle and 0.17 or 0.13), size * 0.13, true, 0, 0, angle)
    gather(spot.x, spot.y, spot.z - 1, spot.z + 1, "trail")
    stepAside(spot)
    Store.add(spot)
    for i = 1, nears do link(near[i], spot) end
    -- Many stay where they are, some run down a little, few come to the floor. Each gathers for a time of its own before it goes.
    if volume < 0.03 then return end
    local way = RB.rnd(0, 1)
    if way > (angle and 0.45 or 0.22) then return end
    local s, c = math.sin(spot.angle), math.cos(spot.angle)
    -- from the lower end of the drop
    local du = angle and c * spot.along * 0.7 * (s < 0 and 1 or -1) * min(1, abs(s) * 1.5) or 0
    local dz = -(angle and spot.along * 0.62 * abs(s) + spot.across * 0.08 or spot.across * 0.5) / Shapes.METRES
    later(h, RB.rnd(0.018, 0.045), RB.rnd(0.3, 3.5), function(try) return du + (try > 2 and RB.bell() * 0.03 or 0), dz end, nil, way < (angle and 0.08 or 0.03), spot)
    -- it may have stepped aside
    if waiting[#waiting] and waiting[#waiting].own == spot then waiting[#waiting].h.x, waiting[#waiting].h.y = spot.x, spot.y end
end

-- A splash that has to go, with its runs: they grow pale together.
local LEAVES = 4         -- seconds
local leaving = {}
local function sendAway(splash)
    if not splash.runs then return Store.remove(splash) end
    local group = { splash }
    for i = 1, #splash.runs do group[i + 1] = splash.runs[i] end
    local listed = {}
    local live = Store.live()
    for i = 1, #live do listed[live[i]] = true end
    for i = 1, #group do
        local m = group[i]
        if not m.gone then
            -- drawn anew in each frame from now on
            m.leaving, m.isLive = RB.washed(m, m.tile), true
            if not listed[m] then Store.wake(m) end
            Store.changed(m.chunk)
        end
    end
    leaving[#leaving + 1] = { at = RB.now, group = group }
end

local function growPale()
    for i = #leaving, 1, -1 do
        local part = min(1, (RB.now - leaving[i].at) / LEAVES)
        local group = leaving[i].group
        for k = 1, #group do
            local m = group[k]
            if not m.gone then m.wash = m.wash + max(0, m.leaving + (1 - m.leaving) * part - RB.washed(m, m.tile)) end
        end
        if part >= 1 then
            Store.remove(group[1])
            table.remove(leaving, i)
        end
    end
end

-- Large marks on one face are limited too: the oldest gives way.
local function makePlace(h)
    local c = Store.chunk(floor(h.tile.x / 8), floor(h.tile.y / 8), h.tile.z)
    if not c then return end
    local n, old = 0, nil
    for i = 1, #c.marks do
        local m = c.marks[i]
        if m.tile == h.tile and m.axis == h.axis and m.kind == "wall" and not m.gone and not m.leaving then
            n = n + 1
            old = old or m
        end
    end
    if n >= 10 then sendAway(old) end
end

-- The mark of a whole splash: dark middle, pale halo, blots and dots. size: width in tiles.
function Faces.splash(h, size, born)
    makePlace(h)
    local splash = Store.add(newMark(h, "wall", Shapes.pick(Shapes.sheets.wall), size / 2, size / 2 * RB.rnd(0.85, 1.1), false, 0, 0, nil, born))
    runsBelow(h, size, born, splash)
end

-- A scatter of fine dots.
function Faces.speck(h, size, du, dz, angle, born)
    if RB.Drops.melt(h.tile, h.axis, h.x, h.y, h.z) then return nil end
    return Store.add(newMark(h, "speck", Shapes.pick(Shapes.sheets.speck), size / 2, size / 2 * RB.rnd(0.7, 1), true, du or 0, dz or 0, angle, born))
end

-- Blood from a wound right in front of the wall: dark blots, and with `low` dots further down as well.
function Faces.close(h, size, low, born)
    makePlace(h)
    local splash = Store.add(newMark(h, "wall", Shapes.pick(Shapes.sheets.wall), size / 2, size / 2 * RB.rnd(0.8, 1), false, 0, 0, nil, born))
    Store.add(newMark(h, "spot", Shapes.pick(Shapes.sheets.spot, Shapes.DROPS), RB.rnd(0.12, 0.19), RB.rnd(0.10, 0.16), false,
        RB.bell() * size * 0.4, RB.bell() * size * 0.12, nil, born + RB.rnd(0, 0.04)))
    runsBelow(h, size, born, splash)
    if not low then return end
    local down = h.z - h.bottom
    for i = 1, 2 do Faces.speck(h, size * RB.rnd(1.1, 1.4), RB.bell() * 0.12, -down * 0.38 * i, -PI / 2 + RB.bell() * 0.5, born + RB.rnd(0.01, 0.05) * i) end
end

---------------------------------------------------------------- drawing

-- A long run is put together from the same picture as the short ones, at the size it has there: down through it, back up through its middle as in a mirror, and down again
-- to its end. Where it turns both sides are the same row of the picture, so there is no joint to be seen. While it grows the upper part stays where it is, the turns move apart
-- and the end with its drop goes ahead. Rows of the picture: 0 to 128, the turns stay between FIRST and FINAL.
local FIRST, FINAL = 9, 119
local function part(m) local v = m.seed * 0.377 return v - floor(v) end
function tall(m)
    if m.pieces and m.drawnLen == m.len and m.drawnOn == m.onWindow then return m.pieces end
    -- one that comes from the floor above begins in the middle of the picture, and one that goes on below ends there
    local r0, r1 = m.top and abs(m.top - m.z) < 0.002 and 64 or 0, m.across > GOAL + 0.01 and 64 or 128
    if r1 == r0 then r1 = 65 end
    local rows, whole, now = r1 - r0, (m.z - m.bottom) * 192, m.len * 192
    local plain = whole <= 80 and rows == 128 and whole or max((50 + 25 * part(m)) * rows / 128, whole * rows / (rows + 2 * (FINAL - FIRST)))
    local scale = min(now, plain) / rows                  -- pixels of the map for a row
    local more = now > plain and (now / scale - rows) / 2 or 0
    local middle = (r0 + r1) / 2
    local share = (FINAL - middle) / (FINAL - FIRST)
    local low, high = middle + more * share, middle - more * (1 - share)       -- it turns up at low, and down again at high
    m.drawnLen, m.drawnOn = m.len, m.onWindow
    local list = {}
    local w, above = m.along, m.onWindow and 0.2 or 0.1
    local ax, ay, bx, by = m.x, m.y - w, m.x, m.y + w
    if m.axis == 2 then ax, ay, bx, by = m.x - w, m.y, m.x + w, m.y end
    local x1, y1, x2, y2 = (ax - ay) * 64, (ax + ay) * 32 - m.z * 192, (bx - by) * 64, (bx + by) * 32 - m.z * 192
    local at = 0
    local function add(from, to)
        local down = at + abs(to - from) * scale
        list[#list + 1] = { tile = m.tile, x = m.x + above, y = m.y + above, z = m.z, late = m.onWindow, x1 = x1, y1 = y1 + at, x2 = x2, y2 = y2 + at, x3 = x2, y3 = y2 + down, x4 = x1, y4 = y1 + down,
            u1 = 0, v1 = from / 128, u2 = 1, v2 = from / 128, u3 = 1, v3 = to / 128, u4 = 0, v4 = to / 128 }
        at = down
    end
    if more <= 0 then add(r0, r1) else
        add(r0, low)
        add(low, high)
        add(high, r1)
    end
    m.pieces = list
    return list
end

-- The images of a mark.
function Faces.pieces(m)
    if m.kind == "trail" then return tall(m) end
    if m.kind ~= "run" then
        if not m.pieces then m.pieces = build(m) end
        return m.pieces
    end
    -- a short run, as in test G: its picture is stretched while it grows
    if m.pieces and m.drawnLen == m.len then return m.pieces end
    if not m.pieces then m.pieces = { { tile = m.tile, u1 = 0, v1 = 0, u2 = 1, v2 = 0, u3 = 1, v3 = 1, u4 = 0, v4 = 1 } } end
    m.drawnLen = m.len
    local p, w = m.pieces[1], m.along
    local ax, ay, bx, by = m.x, m.y - w, m.x, m.y + w
    if m.axis == 2 then ax, ay, bx, by = m.x - w, m.y, m.x + w, m.y end
    local top, low = m.z * 192, (m.z - m.len) * 192
    p.x1, p.y1 = (ax - ay) * 64, (ax + ay) * 32 - top
    p.x2, p.y2 = (bx - by) * 64, (bx + by) * 32 - top
    p.x3, p.y3 = p.x2, (bx + by) * 32 - low
    p.x4, p.y4 = p.x1, (ax + ay) * 32 - low
    -- in front of its upper end, the nearest point
    local above = m.onWindow and 0.2 or 0.1
    p.x, p.y, p.z, p.late = m.x + above, m.y + above, m.z, m.onWindow
    return m.pieces
end

---------------------------------------------------------------- runs

-- It has come to its end: at the foot of the wall it leaves a drop, from the frame of a window or an open edge it falls.
local function finish(m)
    if isShort(m) then return end
    -- A step away from the face, so that the blood ends up in front of it.
    local x, y = m.x, m.y
    if m.axis == 1 then x = x + 0.05 else y = y + 0.05 end
    if m.wall and not m.hang and not m.tile.solid and not m.tile.stairs then
        -- no floor here: the wall goes on one level down, or the blood falls
        local below = RB.tile(m.tile.x, m.tile.y, m.tile.z - 1)
        local bottom, hang = endOf(below, m.axis, m.axis == 1 and m.y or m.x, m.bottom - 0.01)
        gather(m.x, m.y, m.bottom - 3, m.bottom + 3, "trail")
        local top = height(m, m.bottom)
        if bottom and running < MOST_RUNNING + 8 and freeBelow(across(m), top, height(m, bottom) - top, 3.3, 1, m) >= height(m, bottom) - top then
            local n = {}
            for _, k in ipairs({ "axis", "x", "y", "from", "to", "wall", "rough", "along", "angle", "flip", "alpha", "drip" }) do n[k] = m[k] end
            n.kind, n.look, n.tile, n.z, n.bottom, n.top, n.hang, n.small, n.born = "trail", m.look, below, m.bottom, bottom, m.bottom, hang, false, RB.now
            RB.setTimes(n, false)
            n.final = m.final ~= m.bottom and m.final or nil
            n.across = n.final and n.final < bottom - 0.01 and ON or GOAL
            startRun(n, m.volume, 0, m.source)
            n.seed = m.seed
            return
        end
        m.drip = true
    end
    if m.drip or m.hang then RB.Drops.add(x, y, m.bottom, 0, 0, 0, 0.8, 0, "drip", m.tile)
    else RB.Drops.mark(x, y, floor(m.bottom + 0.01), 0.6 + min(0.35, m.volume * 3)) end
end

-- It starts fast and gets slower on its way; a short one comes to a halt. Each has its own time: half a wall takes 6 to 26 seconds.
local function lengthAt(m) return isShort(m) and m.way * (2 - m.way) or m.way * (1.75 - 0.75 * m.way) end

local function flow(m, dt)
    if m.wait0 > 0 then
        m.wait0 = m.wait0 - dt
        return
    end
    local whole = m.z - m.bottom
    local own = m.seed * 0.618
    own = own - floor(own)
    local seconds = (isShort(m) and (4 + 11 * own) * (0.45 + 1.6 * whole) or (6 + 20 * own) * (0.5 + whole)) * (m.rough and 1.25 or 1)
    -- never quite even, but it does not stop
    m.way = min(1, m.way + dt / seconds * (0.65 + 0.7 * RB.noise(RB.now * 0.9 + m.seed, m.seed)))
    m.len = whole * lengthAt(m)
    if m.way >= 1 then m.run, m.len = false, whole end
    for i = m.meets and #m.meets or 0, 1, -1 do
        -- it has just gone through a drop
        local spot, at = m.meets[i], 0
        for k = 1, #spot.cuts do
            if spot.cuts[k].run == m then at = spot.cuts[k].at end
        end
        if m.len * 192 >= at - 0.01 then
            table.remove(m.meets, i)
            cutAgain(spot)
        end
    end
    if m.way >= 1 then
        m.born, m.madeAt = RB.now - m.appear, RB.now   -- it was wet all along until now
        finish(m)
    end
end

function Faces.update(dt)
    if #waiting > 0 and not RB.isLate() then beginRuns() end
    if #leaving > 0 then growPale() end
    running = 0
    local live = Store.live()
    for i = 1, #live do
        local m = live[i]
        if m.run and not m.gone then
            running = running + 1
            if RB.now >= m.born then flow(m, dt) end
        end
    end
end

function Faces.reset() running, waiting, leaving = 0, {}, {} end
