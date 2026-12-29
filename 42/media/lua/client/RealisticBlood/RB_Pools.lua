-- Puddles. Each dead body gets at most one. It creeps out of the wound as a narrow stream, widens, narrows and
-- widens again, to one side and beside the body. Then it dries from its thin edges to the middle and stays.
-- A puddle grows and dries through frames in which a threshold runs over a mask; it is never scaled.
require "RealisticBlood/RB_Floor"

local RB = RealisticBlood
local Shapes, Store, Floor = RB.Shapes, RB.Store, RB.Floor
local Pools = {}
RB.Pools = Pools

local floor, max, min, sqrt, cos, sin, abs = math.floor, math.max, math.min, math.sqrt, math.cos, math.sin, math.abs
local PI = math.pi

-- Frames in a sheet: 0-14 growing, 15-27 the wet layer drying away, 28 the dry layer, 29 reflections.
local GROWN, GONE, DRY, GLOSS, FRAMES = 14, 28, 28, 29, 30
Pools.DRY, Pools.GLOSS, Pools.FRAMES = DRY, GLOSS, FRAMES
local REST = 5   -- seconds a puddle lies still before it begins to dry
-- A puddle that stops growing half way keeps the outline it has then. There are pictures for these frames (tools/turned.py).
local CUTS = { 2, 4, 6, 8, 10, 12 }

-- The share of its time after which a growing puddle gets to a frame: it runs fast at first, then slower and slower.
local function shareAt(frame) return 1 - sqrt(max(0, 1 - frame / GROWN)) end

-- Seconds a puddle grows. One that was cut short is done as soon as it has its last outline.
local function growth(p) return p.full and p.grow * shareAt(p.full) or p.grow end
Pools.growth = growth
function Pools.grows(p) return RB.now < p.born + growth(p) end

local recent = {}       -- shapes used last, so that no two alike lie next to each other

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

local hitX, hitY, hit = 0, 0, false
local function covers(cx, cy, r)
    if (cx - hitX) * (cx - hitX) + (cy - hitY) * (cy - hitY) < r * r then hit = true end
end

-- The puddle at a point, the last one if there are several.
function Pools.at(x, y, z)
    local near = Store.poolsNear(x, y, z, 0.8)
    for i = #near, 1, -1 do
        local p = near[i]
        if RB.now > p.born + min(growth(p), p.grow * shareAt(10)) then
            hitX, hitY, hit = x, y, false
            circles(outlineOf(p), p.x, p.y, p.dx, p.dy, p.flip, p.scale, covers)
            if hit then return p end
        end
    end
    return nil
end

-- Share of the floor around a point that is under puddles already.
function Pools.coverage(x, y, z, radius)
    local all = 0
    local near = Store.poolsNear(x, y, z, radius + 0.5)
    for i = 1, #near do
        local p = near[i]
        local d = sqrt((p.midX - x) * (p.midX - x) + (p.midY - y) * (p.midY - y))
        if d < radius + 0.5 then all = all + p.area * min(1, (radius + 0.5 - d) / 0.5) end
    end
    return min(1, all / (PI * radius * radius))
end

---------------------------------------------------------------- stage

local stage = { frame = 0, wet = 1, dry = 0, gloss = 0, aged = 0, growing = false }

-- frame: 0-28, the frame of the wet layer. wet, dry, gloss: strength of the layers. aged: how far the wet layer has the colour of the dry one. The table is reused.
function Pools.stage(p)
    local age = RB.now - p.born
    if age <= 0 then return nil end
    stage.growing, stage.wet, stage.dry, stage.aged = false, 1, 0, 0
    local grow = growth(p)
    if p.full and age >= grow then
        -- it stopped growing before it was complete; it keeps that outline and only changes its colour
        local q = max(0, min(1, (age - grow - REST) / (p.dry * RB.drySpeed())))
        stage.frame, stage.aged, stage.gloss = p.full, q, max(0, 1 - q * 2.2) * p.full / GROWN
        return stage
    end
    if age < grow then
        local left = 1 - age / p.grow
        stage.frame = min(p.full or GROWN, GROWN * (1 - left * left))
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
function Pools.rests(p) return p.born + growth(p) + 0.05 end

function Pools.isDry(p) return RB.now > p.born + growth(p) + REST + p.dry * RB.drySpeed() end

---------------------------------------------------------------- a new puddle

local KIND = { smooth = "pool", ragged = "rag", soft = "soft" }

-- frame: the last one it gets to, nil if it becomes whole.
local function stopAt(p, frame)
    p.full = frame and frame < GROWN and frame or nil
    p.turned = p.full and p.kind .. "_" .. p.full or p.kind
end

local function lay(p)
    local s = p.scale
    local ahead = (Shapes.POOL_W / 2 - Shapes.POOL_START) * s
    p.midX, p.midY = Floor.toPixel(p.x + p.dx * ahead, p.y + p.dy * ahead, p.zoom)
    p.x, p.y = p.midX - p.dx * ahead, p.midY - p.dy * ahead
    p.area = outlineOf(p).area * s * s
    p.isPool, p.tile = true, RB.tile(floor(p.x), floor(p.y), p.z)
end

-- The quads of a puddle. They are found once the map under it is loaded.
function Pools.pieces(p)
    if not p.pieces then
        local home = RB.tile(floor(p.x), floor(p.y), p.z)
        if not home.square then return nil end
        p.pieces = Shapes.onFloor(home, p.midX, p.midY, Shapes.POOL_W / 2 * p.scale, Shapes.POOL_H / 2 * p.scale, p.dx, p.dy, p.flip)
    end
    return p.pieces
end

-- Puddles that touch: their edges must not show inside the common shape.
local function markTouching(p)
    local near = Store.poolsNear(p.midX, p.midY, p.z, 1)
    for i = 1, #near do
        local o = near[i]
        if o ~= p then
            p.touching, o.touching = true, true
            Store.changed(o.chunk)
        end
    end
end

-- Finds the way a puddle runs: away from walls and furniture, beside the body and clear of other puddles.
local function choose(home, x, y, z, kind, scale, body)
    local outlines = Shapes.outlines[kind]
    local best, bestScore
    local start = RB.rnd(0, PI * 2)
    local bodyAngle = body and body.angle or 0
    local bx, by = body and body.x or x, body and body.y or y
    local ca, sa = cos(bodyAngle), sin(bodyAngle)
    local others = Store.poolsNear(x, y, z, 1.8)
    for i = 1, 14 do
        local shape = ZombRand(#outlines)
        local angle = start + i / 14 * PI * 2
        local dir, dx, dy = Floor.direction(kind, cos(angle), sin(angle))
        local flip = 1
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
            for n = 1, #others do
                local ex, ey = others[n].midX - cx, others[n].midY - cy
                local d = ex * ex + ey * ey
                if d < 0.16 then score = score - 0.6 elseif d < 0.36 then score = score - 0.2 end
            end
        end)
        if not best or score > bestScore then
            best, bestScore = best or {}, score
            best.shape, best.flip, best.dx, best.dy, best.dir = shape, flip, dx, dy, dir
        end
    end
    return best, bestScore
end

-- On boards and tiles the blood runs a little further along the joints.
local function seams(p, mat)
    if not mat.seams or p.full then return end
    local outline = outlineOf(p)
    for _ = 1, 1 + ZombRand(3) do
        local c = outline[3 + ZombRand(#outline - 3)]
        local a, b = c[1] * p.scale, c[2] * p.scale * p.flip
        local x, y = p.x + p.dx * a - p.dy * b, p.y + p.dy * a + p.dx * b
        local way = RB.chance(0.5) and 1 or -1
        local dx, dy = way, 0
        if mat.seams == 2 and RB.chance(0.5) then dx, dy = 0, way end
        local reach = c[3] * p.scale
        local sx, sy = x + dx * reach, y + dy * reach
        if Shapes.reach(p.tile, floor(sx), floor(sy)) then RB.Drops.seam(sx, sy, p.z, dx, dy, RB.rnd(0.10, 0.17), p) end
    end
end

-- Fine drops around it, fewer and fewer further out.
local function speckle(p)
    for _ = 1, 1 + ZombRand(3) do
        local a = RB.rnd(0, PI * 2)
        local r = RB.rnd(0.12, 0.34)
        local x, y = p.midX + cos(a) * r - p.dx * 0.1, p.midY + sin(a) * r - p.dy * 0.1
        if Shapes.reach(p.tile, floor(x), floor(y)) then RB.Drops.speck(x, y, p.z, cos(a), sin(a), p.born + RB.rnd(-0.6, 2.5)) end
    end
end

local growing = {}      -- puddles whose body must stay where it is
local rests = {}        -- by serial number: the area that had not been covered yet when a puddle was cut short, and the seconds it would have taken
local nextSerial = 1

-- body: x, y and angle of the body it comes from. size: smallest and largest scale of the shape; 1 is about a tile long. delay: seconds until it starts.
-- time: seconds until it is whole.
function Pools.start(body, x, y, z, size, delay, time)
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
    local size, along, zoom = Floor.poolSize(kind, Shapes.POOL_W / 2 * scale)
    if along / (Shapes.POOL_W / 2) > scale * 1.45 then
        -- There is no room for a puddle, or the wound hardly bleeds: a few blots.
        RB.Drops.splash(x, y, z, way.dx, way.dy)
        for _ = 1, 2 do
            local bx, by = x + RB.bell() * 0.4, y + RB.bell() * 0.4
            if Shapes.reach(home, floor(bx), floor(by)) then RB.Drops.mark(bx, by, z, RB.rnd(0.8, 1.2)) end
        end
        return nil
    end
    scale = along / (Shapes.POOL_W / 2)
    recent[#recent + 1] = way.shape
    if #recent > 5 then table.remove(recent, 1) end
    local p = {
        x = x, y = y, z = z, kind = kind, shape = way.shape, flip = way.flip, dx = way.dx, dy = way.dy, scale = scale,
        born = RB.now + delay, grow = (time or RB.rnd(60, 90)) / RB.growSpeed(), dry = RB.rnd(360, 720), wash = 0, dryAt = RB.rain, mat = mat, serial = nextSerial,
        turned = kind, size = size, zoom = zoom, dir = way.dir,
    }
    nextSerial = nextSerial + 1
    growing[#growing + 1] = p
    lay(p)
    Store.add(p)
    Floor.growSoon(p)
    markTouching(p)
    Shapes.texture(Pools.sheet(p))
    if kind == "pool" then speckle(p) end
    return p
end

-- Sheet of a puddle and the number of its shape there.
function Pools.sheet(p) return Shapes.sheets[p.kind .. floor(p.shape / 3)], p.shape % 3 end

-- Puts back a puddle from the save.
function Pools.restore(p)
    if not Shapes.outlines[p.kind] or not outlineOf(p) then return end
    local size, along, zoom = Floor.poolSize(p.kind, Shapes.POOL_W / 2 * p.scale)
    -- puddles of older saves are turned a little, to a direction there is a picture for
    p.size, p.zoom, p.scale, p.flip = size, zoom, along / (Shapes.POOL_W / 2), 1
    p.dir, p.dx, p.dy = Floor.direction(p.kind, p.dx, p.dy)
    stopAt(p, p.full)
    lay(p)
    p.serial = nextSerial
    nextSerial = nextSerial + 1
    Store.add(p)
    markTouching(p)
    -- it was still growing: its body has to be found again
    if Pools.grows(p) then
        p.lost = true
        growing[#growing + 1] = p
    end
end

-- The body is gone from here: the puddle stays as large as it is now. There are pictures for every second frame: what has begun to show of the next one
-- comes in fully within a moment, or goes if it can hardly be seen yet.
local BEGUN, FINISH = 0.3, 1.5
function Pools.cut(p)
    if p.gone or p.wasCut or not Pools.grows(p) then return end
    p.body, p.lost, p.wasCut = nil, nil, true
    local before, left = p.full or GROWN, p.born + growth(p) - RB.now
    local frame = RB.now > p.born and Pools.stage(p).frame or 0
    local last = floor(frame / 2) * 2
    if frame - last > BEGUN * 2 then last = last + 2 end
    last = min(before, last)
    if last == 0 then
        rests[p.serial] = { p.area, left }
        Store.remove(p)
        return
    end
    if frame < last then
        -- the same curve, but it gets there soon
        local a, b = shareAt(frame), shareAt(last)
        p.grow = min(p.grow, FINISH / (b - a))
        p.born = RB.now - a * p.grow
    end
    stopAt(p, last)
    rests[p.serial] = { p.area * (1 - last / before), left }
    p.area = p.area * last / before
end

-- Lets a new puddle grow to a given area at most, in the time it was given.
function Pools.limit(p, area)
    if p.area <= area then return end
    local last = min(CUTS[#CUTS], max(CUTS[1], floor(area / p.area * GROWN / 2 + 0.5) * 2))
    stopAt(p, last)
    p.grow = p.grow / shareAt(last)
    p.area = min(area, p.area * last / GROWN)
end

-- What is left in the body a puddle came from, as an area, and the seconds it needs to run out. Can be asked once. Nil: nothing.
function Pools.takeRest(serial)
    if not serial then return nil end
    local left = rests[serial]
    rests[serial] = nil
    if not left then return nil end
    return left[1], left[2]
end

function Pools.isWet(x, y, z)
    local near = Store.poolsNear(x, y, z, 1.2)
    for i = 1, #near do
        local p = near[i]
        if abs(p.x - x) < 0.1 and abs(p.y - y) < 0.1 and RB.now > p.born and RB.now < p.born + growth(p) + REST + p.dry * RB.drySpeed() * 0.4 then return true end
    end
    return false
end

-- The body a puddle came from, after its part of the map was away or the game was loaded. Its corpse knows where its puddle began (Corpses: sign).
local function findBody(p)
    local bx, by = floor(p.x), floor(p.y)
    for y = by - 1, by + 1 do
        for x = bx - 1, bx + 1 do
            local square = getCell():getGridSquare(x, y, p.z)
            if not square then return nil, true end      -- not all of it is there yet
            local list = square:getStaticMovingObjects()
            for i = 0, list:size() - 1 do
                local body = list:get(i)
                if instanceof(body, "IsoDeadBody") then
                    local data = body:getModData()
                    if data.RB_x and data.RB_z == p.z and abs(data.RB_x - p.x) < 0.01 and abs(data.RB_y - p.y) < 0.01 then
                        data.RB_pool = p.serial
                        return body
                    end
                end
            end
        end
    end
    return nil
end

local LOOK = 1      -- seconds between two looks for a body, and how long its tiles must have been there before it counts as taken away

-- Looks after the puddles that still grow: if the body is taken away or pushed aside no more comes out here.
local function watch(p)
    if p.lost then
        if RB.now < (p.lookAt or 0) then return end
        p.lookAt = RB.now + LOOK
        local body, away = findBody(p)
        if body then p.body, p.bodyX, p.bodyY, p.lost, p.missed = body, nil, nil, nil, nil
        elseif away then p.missed = nil
        elseif p.missed then Pools.cut(p)
        else p.missed = true end
        return
    end
    local body = p.body
    if not body then return end
    p.bodyX, p.bodyY = p.bodyX or body:getX(), p.bodyY or body:getY()
    if body:getStaticMovingObjectIndex() < 0 then
        if getCell():getGridSquare(floor(p.bodyX), floor(p.bodyY), p.z) then Pools.cut(p) else p.body, p.lost, p.lookAt = nil, true, nil end
    elseif abs(body:getX() - p.bodyX) + abs(body:getY() - p.bodyY) > 0.2 then Pools.cut(p) end
end

function Pools.update()
    local n, count = 0, #growing
    for i = 1, count do
        local p = growing[i]
        if not p.gone and Pools.grows(p) then
            watch(p)
            n = n + 1
            growing[n] = p
        else
            p.body, p.lost = nil, nil
            if not p.gone and p.tile.square then seams(p, p.mat) end
        end
    end
    for i = count, n + 1, -1 do growing[i] = nil end
    if n > 0 then Floor.grow(growing) end
end

function Pools.reset() recent, growing, rests = {}, {}, {} end
