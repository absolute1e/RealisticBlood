-- Blood lying on the floor. The floor is split into small cells holding some volume of blood; blood
-- runs from fuller cells to emptier ones, follows small bumps, joins other puddles, goes down
-- stairs, stops at walls and furniture, and soaks into soft ground. Then it slowly dries.
require "RealisticBlood/RB_Surfaces"

local RB = RealisticBlood
local Fluid = {}
RB.Fluid = Fluid

local N = 12                -- cells per tile side
local STEP = 1 / 12         -- seconds between simulation steps
local RATE = 0.12           -- share of a level difference that moves in one step; low = thick blood
local SLOPE = 34            -- how much a floor level counts as extra depth (stairs)
local MAX_STEPS_CELLS = 700 -- most cells simulated in one step
local SETTLE = 2.5          -- seconds a puddle still levels out after the last blood was added
local KEEP_OFF = 0.1        -- how far the picture of a cell stays away from a wall

Fluid.N = N

Fluid.changes = 0   -- grows whenever something changes on the floor

local floor, max, min = math.floor, math.max, math.min
local nextId = 1   -- every puddle has a number; its cells are kept and removed together
local cells = {}   -- key -> cell, including dry neighbours
local wet = {}     -- cells that hold blood
local active = {}  -- cells whose blood may still move
local timer, soakTimer, dryTimer, cleanTimer = 0, 0, 0, 0

Fluid.wet = function() return wet end

-- Four straight neighbours, then four diagonal ones: with all eight a puddle grows round.
local DX = { 1, -1, 0, 0, 1, 1, -1, -1 }
local DY = { 0, 0, 1, -1, 1, -1, 1, -1 }
local WEIGHT = { 1, 1, 1, 1, 0.6, 0.6, 0.6, 0.6 }

-- True for a point under closed furniture, where blood cannot go.
local function inside(tile, x, y)
    local box = tile.box
    if not box or not box.closed then return false end
    local fx, fy = x - tile.x, y - tile.y
    return fx > box.x0 and fx < box.x1 and fy > box.y0 and fy < box.y1
end

local function getCellAt(cx, cy, tz)
    local key = ((tz + 32) * 1048576 + cy) * 1048576 + cx
    local c = cells[key]
    if c ~= nil then return c end
    local tile = RB.tile(floor(cx / N), floor(cy / N), tz)
    if not tile.solid then return nil end
    local x, y = (cx + 0.5) / N, (cy + 0.5) / N
    if inside(tile, x, y) then return nil end
    local h1, h2, h3 = RB.hash(cx, cy), RB.hash(cy + 17, cx - 5), RB.hash(cx + 91, cy + 33)
    local z = RB.floorHeight(tile, x, y)
    local mat = tile.mat
    c = {
        key = key, cx = cx, cy = cy, tz = tz, tile = tile, mat = mat,
        x = x + (h1 - 0.5) * 0.2 / N, y = y + (h2 - 0.5) * 0.2 / N, z = z,
        v = 0,   -- blood on the surface
        s = 0,   -- blood absorbed by the floor
        -- height of the ground: broad waves plus fine grain
        ground = (z - tz) * SLOPE + (RB.noise(cx / 6, cy / 6) * 1.2 + (h3 - 0.5) * 0.2) * mat.rough,
        hold = mat.hold * (0.88 + h2 * 0.24),
        pin = mat.pin * (0.7 + h1 * 0.6),
        size = 0.97 + h3 * 0.06,
        look = floor(h1 * 3.999), shine = RB.noise(cx / 2.6 + 40, cy / 2.6 + 9),
        id = 0, till = 0, wash = 0, px = x, py = y,
        born = RB.now, touched = RB.now, links = nil, moving = false, inWet = false, tight = false,
    }
    cells[key] = c
    return c
end

local function link(c, i)
    local cx, cy = c.cx + DX[i], c.cy + DY[i]
    local tx, ty = floor(cx / N), floor(cy / N)
    if tx ~= c.tile.x or ty ~= c.tile.y then
        local other = RB.tile(tx, ty, c.tz)
        if not other.square then c.partial = true end   -- the map there is not loaded yet
        if not other.solid then return false end
        if tx ~= c.tile.x and ty ~= c.tile.y then
            -- Around a corner only if both ways round it are free.
            local a, b = RB.tile(tx, c.tile.y, c.tz), RB.tile(c.tile.x, ty, c.tz)
            if RB.blocked(c.tile, a) or RB.blocked(c.tile, b) or RB.blocked(a, other) or RB.blocked(b, other) then return false end
        elseif RB.blocked(c.tile, other) then
            return false
        end
    end
    return getCellAt(cx, cy, c.tz) or false
end

local function activate(c)
    if not c.moving then
        c.moving = true
        active[#active + 1] = c
    end
end

function Fluid.newId()
    nextId = nextId + 1
    return nextId
end

-- What a cell holds when a puddle has come to rest, with what the ground under it drinks.
function Fluid.cellVolume(x, y, tz)
    local mat = RB.tile(floor(x), floor(y), tz).mat
    return mat.hold * 1.05 + min(mat.cap, mat.soak * 5)
end

-- Share of the floor around a point that is under puddles already.
function Fluid.coverage(x, y, tz, radius)
    local r = floor(radius * N + 0.5)
    local cx, cy = floor(x * N), floor(y * N)
    local all, covered = 0, 0
    for dy = -r, r do
        for dx = -r, r do
            if dx * dx + dy * dy <= r * r then
                all = all + 1
                local c = cells[((tz + 32) * 1048576 + cy + dy) * 1048576 + cx + dx]
                if c and c.inWet and c.v + c.s > 0.08 then covered = covered + 1 end
            end
        end
    end
    return covered / all
end

local function add(c, volume, id, till)
    if c.id == 0 then c.id = id end
    if till > c.till then c.till = till end
    c.v = c.v + volume
    c.touched = RB.now
    Fluid.changes = Fluid.changes + 1
    if not c.inWet then
        c.inWet = true
        c.born = RB.now
        wet[#wet + 1] = c
    end
    if c.v > c.hold then activate(c) end
end

-- Adds blood of puddle id at a point on floor level tz. Returns false if there is no floor there.
function Fluid.add(x, y, tz, volume, id)
    local c = getCellAt(floor(x * N), floor(y * N), tz)
    if not c then return false end
    add(c, volume, id or Fluid.newId(), RB.now + SETTLE)
    return true
end

-- Blood lying on the surface at a point.
function Fluid.volumeAt(x, y, tz)
    local c = cells[((tz + 32) * 1048576 + floor(y * N)) * 1048576 + floor(x * N)]
    return c and c.v or 0
end

-- The eight neighbours of a cell; false where a wall, an edge or furniture is in the way.
function Fluid.links(c)
    local links = c.links
    if not links or c.partial then
        links = {}
        c.partial, c.tight = false, false
        for i = 1, 8 do
            links[i] = link(c, i)
            if not links[i] then c.tight = true end
        end
        c.links = links
        c.px, c.py = c.x, c.y
        if c.tight then c.px, c.py = RB.keepOff(c.tile, c.x, c.y, KEEP_OFF) end
    end
    return links
end

local diffs = { 0, 0, 0, 0, 0, 0, 0, 0 }

local function flow(c)
    if RB.now > c.till then return false end   -- the puddle has set
    local free = c.v - c.hold
    if free <= 0.01 then return false end
    local links = Fluid.links(c)
    local level = c.v + c.ground
    local total = 0
    for i = 1, 8 do
        local n = links[i]
        diffs[i] = 0
        if n then
            local d = level - n.v - n.ground
            if n.v < 0.05 then d = d - n.pin end
            if d > 0.05 then
                d = d * WEIGHT[i]
                diffs[i] = d
                total = total + d
            end
        end
    end
    if total <= 0 then return false end
    local out = min(total * RATE, free * 0.6)
    if out < 0.003 then return false end
    for i = 1, 8 do
        if diffs[i] > 0 then add(links[i], out * diffs[i] / total, c.id, c.till) end
    end
    c.v = c.v - out
    c.touched = RB.now
    return true
end

local function step()
    local list = active
    active = {}
    local count = #list
    local limit = min(count, MAX_STEPS_CELLS)
    for i = 1, limit do
        local c = list[i]
        c.moving = false
        if flow(c) then activate(c) end
    end
    -- Cells over the limit wait for the next step.
    for i = limit + 1, count do active[#active + 1] = list[i] end
end

-- Soft ground drinks the blood on it until it is full.
local function soak(dt)
    local sink = 30 / RB.drySeconds()   -- a wet surface lasts for about a third of the drying time
    for i = 1, #wet do
        local c = wet[i]
        local mat = c.mat
        if c.v > 0 and c.s < mat.cap then
            local part = min(c.v, mat.soak * dt, mat.cap - c.s)
            c.v = c.v - part
            c.s = c.s + part
            if part > 0.002 then Fluid.changes = Fluid.changes + 1 end
        elseif c.v > 0 and mat.drain and not c.moving then
            -- full ground: the rest sinks deeper
            c.v = max(0, c.v - mat.drain * dt * sink)
            if c.v == 0 then Fluid.changes = Fluid.changes + 1 end
        end
    end
end

-- 1 = fresh, 0 = dry. A dry puddle stays where it is, dark and dull; only rain takes it away.
function Fluid.freshness(c)
    local dry = RB.drySeconds()
    local age = RB.now - c.born
    if age < dry * 0.4 then return 1 end
    return max(0, 1 - (age - dry * 0.4) / (dry * 0.6))
end

-- Rain washes puddles away. Over the limit the oldest ones go, and always whole: a puddle never loses
-- a part of its shape.
local function removeOld(seconds)
    if RB.raining then
        local wash = RB.washing(seconds)
        for i = 1, #wet do
            if wet[i].tile.outside then wet[i].wash = wet[i].wash + wash end
        end
        Fluid.changes = Fluid.changes + 1
    end
    local over = #wet - RB.limits().cells
    local drop = nil
    if over > 0 then
        drop = {}
        local sizes = {}
        for i = 1, #wet do sizes[wet[i].id] = (sizes[wet[i].id] or 0) + 1 end
        -- Cells are listed in the order in which they got wet.
        for i = 1, #wet do
            local c = wet[i]
            if over <= 0 then break end
            if not drop[c.id] and RB.now > c.till then
                drop[c.id] = true
                over = over - sizes[c.id]
            end
        end
    end
    local n, count = 0, #wet
    for i = 1, count do
        local c = wet[i]
        if c.wash >= 1 or (drop and drop[c.id]) then
            c.v, c.s, c.id, c.wash = 0, 0, 0, 0
            c.inWet = false
        else
            n = n + 1
            wet[n] = c
        end
    end
    for i = count, n + 1, -1 do wet[i] = nil end
    if n ~= count then
        Fluid.changes = Fluid.changes + 1
        RB.removed = RB.removed + 1
    end
end

-- Drops the bookkeeping of dry cells so the table does not grow for the whole session. This also
-- notices opened doors and moved furniture.
local function clean()
    cells = {}
    for i = 1, #wet do
        wet[i].links = nil
        wet[i].tight = false
        cells[wet[i].key] = wet[i]
    end
    for i = 1, #active do cells[active[i].key] = active[i] end
end

---------------------------------------------------------------- save
-- Cells from a save wait here until the floor under them is loaded.
local waiting = {}
local waitTimer = 0

Fluid.waiting = function() return waiting end

function Fluid.restore(records, lastId)
    waiting = records
    nextId = max(nextId, lastId)
end

local function restoreLoaded()
    local n, count = 0, #waiting
    for i = 1, count do
        local r = waiting[i]
        local tile = RB.tile(floor(r.cx / N), floor(r.cy / N), r.tz)
        if tile.square then
            local c = getCellAt(r.cx, r.cy, r.tz)
            if c and not c.inWet then
                c.v, c.s, c.born, c.touched, c.wash, c.id, c.till = r.v, r.s, r.born, r.born, r.wash, r.id, 0
                c.inWet = true
                wet[#wet + 1] = c
                Fluid.changes = Fluid.changes + 1
            elseif c then
                -- a puddle that is still growing has reached the cell first
                c.v, c.s, c.born = c.v + r.v, max(c.s, r.s), r.born
            end
        else
            n = n + 1
            waiting[n] = r
        end
    end
    for i = count, n + 1, -1 do waiting[i] = nil end
end

function Fluid.update(dt)
    if #waiting > 0 then
        waitTimer = waitTimer - dt
        if waitTimer <= 0 then
            waitTimer = 1
            restoreLoaded()
        end
    end
    timer = min(timer + dt, STEP * 3)
    while timer >= STEP do
        timer = timer - STEP
        if #active > 0 then step() end
    end
    soakTimer = soakTimer + dt
    if soakTimer > 0.25 then
        soak(soakTimer)
        soakTimer = 0
    end
    dryTimer = dryTimer + dt
    if dryTimer > 2 then
        if #wet > 0 then removeOld(dryTimer) end
        dryTimer = 0
    end
    cleanTimer = cleanTimer + dt
    if cleanTimer > 45 then
        cleanTimer = 0
        clean()
    end
end

function Fluid.reset()
    cells, wet, active, waiting = {}, {}, {}, {}
    nextId, waitTimer = 1, 0
    timer, soakTimer, dryTimer, cleanTimer = 0, 0, 0, 0
end
