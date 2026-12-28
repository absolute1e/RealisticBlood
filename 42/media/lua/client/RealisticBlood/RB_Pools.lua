-- Puddles. Each dead body gets at most one. It creeps out of the wound as a narrow stream, widens, narrows and
-- widens again, to one side and beside the body. Then it dries from its thin edges to the middle and stays.
-- A puddle grows and dries through frames in which a threshold runs over a mask; it is never scaled.
require "RealisticBlood/RB_Shapes"

local RB = RealisticBlood
local Shapes = RB.Shapes
local Pools = {}
RB.Pools = Pools

local floor, max, min, sqrt, cos, sin, abs = math.floor, math.max, math.min, math.sqrt, math.cos, math.sin, math.abs
local PI = math.pi

-- Frames in a sheet: 0-14 growing, 15-27 the wet layer drying away, 28 the dry layer, 29 reflections.
local GROWN, GONE, DRY, GLOSS, FRAMES = 14, 28, 28, 29, 30
Pools.DRY, Pools.GLOSS, Pools.FRAMES = DRY, GLOSS, FRAMES
local REST = 5   -- seconds a puddle lies still before it begins to dry

local pools = {}
local recent = {}       -- shapes used last, so that no two alike lie next to each other
local tidyTimer = 0

Pools.list = function() return pools end
Pools.changed = 0       -- when a puddle was added

---------------------------------------------------------------- outline

-- Calls check(x, y, r) for each circle of an outline laid at (x, y) in direction (dx, dy).
local function circles(outline, x, y, dx, dy, flip, scale, check)
    for i = 1, #outline do
        local c = outline[i]
        local a, b = c[1] * scale, c[2] * scale * flip
        check(x + dx * a - dy * b, y + dy * a + dx * b, c[3] * scale)
    end
end

local function outlineOf(p) return Shapes.outlines[p.kind][p.shape + 1] end

-- The puddle at a point, the last one if there are several.
function Pools.at(x, y, z)
    for i = #pools, 1, -1 do
        local p = pools[i]
        if p.z == z and abs(p.midX - x) < 0.8 and abs(p.midY - y) < 0.8 and RB.now > p.born + p.grow * 0.7 then
            local hit = false
            circles(outlineOf(p), p.x, p.y, p.dx, p.dy, p.flip, p.scale, function(cx, cy, r)
                if (cx - x) * (cx - x) + (cy - y) * (cy - y) < r * r then hit = true end
            end)
            if hit then return p end
        end
    end
    return nil
end

-- Share of the floor around a point that is under puddles already.
function Pools.coverage(x, y, z, radius)
    local all = 0
    for i = 1, #pools do
        local p = pools[i]
        if p.z == z then
            local d = sqrt((p.midX - x) * (p.midX - x) + (p.midY - y) * (p.midY - y))
            if d < radius + 0.5 then all = all + p.area * min(1, (radius + 0.5 - d) / 0.5) end
        end
    end
    return min(1, all / (PI * radius * radius))
end

---------------------------------------------------------------- stage

local stage = { frame = 0, wet = 1, dry = 0, gloss = 0, growing = false }

-- frame: 0-28, the frame of the wet layer. wet, dry, gloss: strength of the layers. The table is reused.
function Pools.stage(p)
    local age = RB.now - p.born
    if age <= 0 then return nil end
    stage.growing, stage.wet, stage.dry = false, 1, 0
    if age < p.grow then
        -- fast at first, then slower and slower
        local left = 1 - age / p.grow
        stage.frame = GROWN * (1 - left * left)
        stage.wet = min(1, age * 4)
        stage.growing, stage.gloss = true, 1 - left
        return stage
    end
    local q = (age - p.grow - REST) / (p.dry * RB.drySpeed())
    if q <= 0 then
        stage.frame, stage.gloss = GROWN, 1
    elseif q < 1 then
        stage.frame, stage.dry, stage.gloss = GROWN + (GONE - GROWN) * q, min(1, q * 14), max(0, 1 - q * 2.2)
    else
        stage.frame, stage.wet, stage.dry, stage.gloss = GONE, 0, 1, 0
    end
    return stage
end

-- Seconds of play after which a puddle no longer changes by the frame.
function Pools.rests(p) return p.born + p.grow + 0.2 end

function Pools.isDry(p) return RB.now > p.born + p.grow + REST + p.dry * RB.drySpeed() end

---------------------------------------------------------------- a new puddle

local KIND = { smooth = "pool", ragged = "rag", soft = "soft" }

local function lay(p)
    local s = p.scale
    local ahead = (Shapes.POOL_W / 2 - Shapes.POOL_START) * s
    p.midX, p.midY = p.x + p.dx * ahead, p.y + p.dy * ahead
    p.area = outlineOf(p).area * s * s
end

-- The quads of a puddle. They are found once the map under it is loaded.
function Pools.pieces(p)
    if p.pieces and (p.checked or 0) > RB.now - 30 and (p.checked or 0) <= RB.now then return p.pieces end
    local home = RB.tile(floor(p.x), floor(p.y), p.z)
    if not home.square then return nil end
    p.checked = RB.now
    p.home = home
    p.pieces = Shapes.onFloor(home, p.midX, p.midY, Shapes.POOL_W / 2 * p.scale, Shapes.POOL_H / 2 * p.scale, p.dx, p.dy, p.flip)
    return p.pieces
end

-- Finds the way a puddle runs: away from walls and furniture, beside the body and clear of other puddles.
local function choose(home, x, y, z, kind, scale, body)
    local outlines = Shapes.outlines[kind]
    local best, bestScore
    local start = RB.rnd(0, PI * 2)
    local bodyAngle = body and body:getAngle() or 0
    local bx, by = body and body:getX() or x, body and body:getY() or y
    local ca, sa = cos(bodyAngle), sin(bodyAngle)
    for i = 1, 14 do
        local shape = ZombRand(#outlines)
        local flip = RB.chance(0.5) and 1 or -1
        local angle = start + i / 14 * PI * 2
        local dx, dy = cos(angle), sin(angle)
        local score = RB.rnd(0, 0.6) + (dx + dy) * 0.35   -- the side the camera sees is a little better
        for k = 1, #recent do
            if recent[k] == shape then score = score - 1.5 end
        end
        circles(outlines[shape + 1], x, y, dx, dy, flip, scale, function(cx, cy, r)
            local tx, ty = floor(cx), floor(cy)
            if not Shapes.reach(home, tx, ty) then score = score - 3 end
            if body then
                local ex, ey = cx - bx, cy - by
                local across, along = abs(ey * ca - ex * sa), abs(ex * ca + ey * sa)
                if across < 0.16 + r * 0.5 and along < 0.85 then score = score - 0.35 end
            end
            for n = 1, #pools do
                local p = pools[n]
                if p.z == z then
                    local ex, ey = p.midX - cx, p.midY - cy
                    local d = ex * ex + ey * ey
                    if d < 0.16 then score = score - 0.6 elseif d < 0.36 then score = score - 0.2 end
                end
            end
        end)
        if not best or score > bestScore then
            best, bestScore = best or {}, score
            best.shape, best.flip, best.dx, best.dy = shape, flip, dx, dy
        end
    end
    return best, bestScore
end

-- On boards and tiles the blood runs a little further along the joints.
local function seams(p, mat)
    if not mat.seams then return end
    local outline = outlineOf(p)
    for _ = 1, 2 + ZombRand(3) do
        local c = outline[3 + ZombRand(#outline - 3)]
        local a, b = c[1] * p.scale, c[2] * p.scale * p.flip
        local x, y = p.x + p.dx * a - p.dy * b, p.y + p.dy * a + p.dx * b
        local way = RB.chance(0.5) and 1 or -1
        local dx, dy = way, 0
        if mat.seams == 2 and RB.chance(0.5) then dx, dy = 0, way end
        local reach = c[3] * p.scale
        RB.Drops.seam(x + dx * reach, y + dy * reach, p.z, dx, dy, RB.rnd(0.10, 0.17), p)
    end
end

-- Fine drops around it, fewer and fewer further out.
local function speckle(p)
    local n = 2 + ZombRand(3)
    for i = 1, n do
        local a = RB.rnd(0, PI * 2)
        local r = RB.rnd(0.12, 0.34)
        local x, y = p.midX + cos(a) * r - p.dx * 0.1, p.midY + sin(a) * r - p.dy * 0.1
        RB.Drops.speck(x, y, p.z, cos(a), sin(a), RB.rnd(0.34, 0.55), 0.8, p.born + RB.rnd(-0.6, p.grow * 0.5))
    end
end

-- size: smallest and largest scale of the shape; 1 is about a tile long. delay: seconds until it starts.
function Pools.start(body, x, y, z, size, delay)
    local home = RB.tile(floor(x), floor(y), z)
    if home.water then
        for _ = 1, 3 do RB.Drops.cloud(x + RB.bell() * 0.4, y + RB.bell() * 0.4, z, RB.rnd(1.6, 2.6)) end
        return nil
    end
    if not home.solid then return nil end
    local mat = home.mat
    local kind = KIND[mat.look]
    local scale = RB.rnd(size[1], size[2])
    -- Where the floor is bloody already a new body adds little.
    local free = 1 - Pools.coverage(x, y, z, 0.6) / RB.tileLimit()
    scale = min(1.03, scale) * sqrt(max(0.16, free))
    local way
    for _ = 1, 4 do
        local score
        way, score = choose(home, x, y, z, kind, scale, body)
        if score > -3 then break end
        scale = scale * 0.82   -- too little room
    end
    scale = scale * RB.poolSize() * sqrt(min(2, RB.flowAmount()))
    recent[#recent + 1] = way.shape
    if #recent > 5 then table.remove(recent, 1) end
    local p = {
        x = x, y = y, z = z, kind = kind, shape = way.shape, flip = way.flip, dx = way.dx, dy = way.dy, scale = scale,
        born = RB.now + delay, grow = RB.rnd(3, 6) / RB.growSpeed(), dry = RB.rnd(360, 720), wash = 0, mat = mat, body = body,
    }
    lay(p)
    pools[#pools + 1] = p
    Pools.changed = RB.now
    Shapes.texture(Pools.sheet(p))
    seams(p, mat)
    if kind == "pool" then speckle(p) end
    return p
end

-- Sheet of a puddle and the number of its shape there.
function Pools.sheet(p) return Shapes.sheets[p.kind .. floor(p.shape / 3)], p.shape % 3 end

-- Puts back a puddle from the save.
function Pools.restore(p)
    if not Shapes.outlines[p.kind] or not outlineOf(p) then return end
    lay(p)
    pools[#pools + 1] = p
end

-- True if another puddle touches this one: their edges must not show inside the common shape.
function Pools.touches(p)
    if p.touchCount == #pools then return p.touching end
    p.touchCount, p.touching = #pools, false
    for i = 1, #pools do
        local o = pools[i]
        if o ~= p and o.z == p.z and abs(o.midX - p.midX) < 1 and abs(o.midY - p.midY) < 1 then p.touching = true end
    end
    return p.touching
end

function Pools.update(dt)
    tidyTimer = tidyTimer + dt
    if tidyTimer < 1 or #pools == 0 then return end
    local wash = RB.raining and RB.washing(tidyTimer) or 0
    tidyTimer = 0
    local over = #pools - RB.limits().pools
    local n, count = 0, #pools
    for i = 1, count do
        local p = pools[i]
        if wash > 0 and RB.tile(floor(p.x), floor(p.y), p.z).outside then p.wash = p.wash + wash end
        -- The body was taken away before the blood began to run.
        local stopped = p.body and RB.now < p.born and p.body:getStaticMovingObjectIndex() < 0
        if RB.now > p.born then p.body = nil end
        if i > over and p.wash < 1 and not stopped then
            n = n + 1
            pools[n] = p
        end
    end
    for i = count, n + 1, -1 do pools[i] = nil end
    if n ~= count then RB.removed = RB.removed + 1 end
end

function Pools.reset()
    pools, recent, tidyTimer = {}, {}, 0
    Pools.changed = 0
end
