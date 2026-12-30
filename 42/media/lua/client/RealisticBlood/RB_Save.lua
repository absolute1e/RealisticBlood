-- Keeps the blood in the save: every puddle and mark with its shape and its stage of drying.
-- Everything is written as plain numbers into the save's mod data when the game saves.
require "RealisticBlood/RB_Wounds"

local RB = RealisticBlood
local Store = RB.Store
local Save = {}
RB.Save = Save

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local FORMAT = 3

local MATERIAL_NAMES = { "Ceramic", "Metal", "Wood", "Concrete", "Carpet", "Grass", "Dirt", "Gravel", "Sand", "Snow", "Tiles" }
local KINDS = { "spot", "speck", "wall", "run", "flesh", "burst", "trail" }
local TURNED_NAMES = { "burst", "spray", "splash", "seam", "flesh", "speck", "drop", "streak", "dot", "tear", "dust", "blot", "line" }      -- new ones only at the end: saves know them by number
local POOL_KINDS = { "pool", "rag", "soft" }

local function indexOf(list, value)
    for i = 1, #list do
        if list[i] == value then return i end
    end
    return 0
end

local function materialIndex(mat)
    for i = 1, #MATERIAL_NAMES do
        if RB.MATERIALS[MATERIAL_NAMES[i]] == mat then return i end
    end
    return 0
end

local function short(v) return floor(v * 1000 + 0.5) / 1000 end
local function bit(v) return v and 1 or 0 end
local function age(at) return short(RB.now - at) end

-- False while there is no game whose blood could be written.
local ready = false

function Save.reset() ready = false end

-- Numbers per record.
local SPOT, FACE, POOL = 20, 31, 15
local NONE = -1   -- written where there is no value

local list, n = nil, 0
local function put(...)
    local values = { ... }
    for i = 1, #values do list[n + i] = values[i] end
    n = n + #values
end

local function putFloor(m)
    put(indexOf(KINDS, m.kind), short(m.x), short(m.y), m.tile.x, m.tile.y, m.tile.z, m.height and short(m.height) or NONE, short(m.along),
        short(m.across), short(m.dx))
    put(short(m.dy), indexOf(TURNED_NAMES, m.turned), m.look, age(m.born), short(m.appear), short(m.dry), m.wait and short(m.wait) or NONE, m.fade and short(m.fade) or NONE,
        short(RB.washed(m, m.tile)), bit(m.over))
end

-- A run has no angle. There its place says which mark of this save it came out of, counted from 1; 0 in saves of older versions.
local function isRun(m) return m.kind == "run" or m.kind == "trail" end

local function putFace(m)
    put(indexOf(KINDS, m.kind), m.tile.x, m.tile.y, m.tile.z, m.axis, short(m.x), short(m.y), short(m.z), short(m.bottom), short(min(99, m.top or 99)))
    put(m.from and short(m.from) or NONE, m.to and short(m.to) or NONE, bit(m.wall), bit(m.rough), short(m.along), short(m.across), isRun(m) and (m.source and m.source.number or 0) or short(m.angle), m.flip,
        m.look, age(m.born))
    put(short(m.appear), short(m.dry), m.wait and short(m.wait) or NONE, m.fade and short(m.fade) or NONE, short(RB.washed(m, m.tile)), short(m.volume or 0),
        short(m.len or 0), bit(m.run), short(m.seed or 0), bit(m.hang), bit(m.drip))
end

local function putPool(p)
    put(short(p.x), short(p.y), p.z, indexOf(POOL_KINDS, p.kind), p.shape, p.flip, short(p.dx), short(p.dy), short(p.scale), age(p.born))
    put(short(p.grow), short(p.dry), short(RB.washed(p, p.tile)), materialIndex(p.mat), p.full or 0)
end

-- The rugs and the furniture blood lies on: which list (1 marks, 2 puddles) and which one of it, tile, kind (0: it was taken away), number of the name of its sprite.
local ONTO = 6
local onto, names, numbers = nil, nil, nil
local function putOnto(which, number, m)
    for i = 1, m.onto and #m.onto or 0 do
        local o = m.onto[i]
        if not numbers[o.name] then
            names[#names + 1] = o.name
            numbers[o.name] = #names
        end
        local k = #onto
        onto[k + 1], onto[k + 2], onto[k + 3], onto[k + 4], onto[k + 5], onto[k + 6] = which, number, o.x, o.y, o.gone and 0 or o.kind, numbers[o.name]
    end
end

function Save.write()
    if not ready then return end
    local data = ModData.getOrCreate("RealisticBlood")
    local spots, faces, pools = {}, {}, {}
    onto, names, numbers = {}, {}, {}
    list, n = spots, 0
    local spot, pool = 0, 0
    Store.each(false, function(m)
        if not m.axis and not m.life and RB.stage(m) ~= false then
            putFloor(m)
            spot = spot + 1
            putOnto(1, spot, m)
        end
    end)
    list, n = faces, 0
    local number = 0
    Store.each(false, function(m)
        if m.axis and RB.stage(m) ~= false then
            number = number + 1
            m.number = number
            putFace(m)
        end
    end)
    list, n = pools, 0
    Store.each(true, function(p)
        putPool(p)
        pool = pool + 1
        putOnto(2, pool, p)
    end)
    list = nil
    data.onto, data.names = onto, names
    onto, names, numbers = nil, nil, nil
    data.format, data.spots, data.faces, data.pools = FORMAT, spots, faces, pools
    data.cells, data.lastId, data.cellsPerTile = nil, nil, nil
end

local function value(v) if v == NONE then return nil end return v end

-- A save from version 2: puddles were made of small cells there. Each becomes one dried puddle of about its size.
local function readOldPuddles(data)
    local d, per = data.cells, data.cellsPerTile
    if not d or not per then return end
    local groups = {}
    for i = 1, #d - 8, 9 do
        local id = d[i + 7]
        local g = groups[id]
        if not g then
            g = { n = 0, x = 0, y = 0, z = d[i + 2], age = d[i + 5] }
            groups[id] = g
        end
        g.n, g.x, g.y, g.age = g.n + 1, g.x + (d[i] + 0.5) / per, g.y + (d[i + 1] + 0.5) / per, min(g.age, d[i + 5])
    end
    for id, g in pairs(groups) do
        local area = g.n / (per * per)
        if area > 0.03 then
            local x, y = g.x / g.n, g.y / g.n
            local look = RB.tile(floor(x), floor(y), g.z).mat
            local kind = look.look == "ragged" and "rag" or look.look == "soft" and "soft" or "pool"
            local scale = max(0.4, min(1, sqrt(area / 0.2)))
            local a = RB.hash(id, 7) * math.pi * 2
            local dx, dy = math.cos(a), math.sin(a)
            RB.Pools.restore({ x = x - dx * 0.5 * scale, y = y - dy * 0.5 * scale, z = g.z, kind = kind, shape = id % #RB.Shapes.outlines[kind],
                flip = id % 2 == 0 and 1 or -1, dx = dx, dy = dy, scale = scale, born = RB.now - g.age - 20, grow = 4, dry = 500, wash = 0, dryAt = RB.rain, mat = look })
        end
    end
end

function Save.read()
    ready = true
    local data = ModData.getOrCreate("RealisticBlood")
    if data.format == 1 then readOldPuddles(data) end
    -- Format 2 is that of versions 3.0 and 3.1: there a mark had any direction and size. It gets the nearest picture.
    if data.format ~= FORMAT and data.format ~= 2 then return end
    local now = RB.now
    -- what each of them lies on
    local lies = { {}, {} }
    local d, called = data.onto or {}, data.names or {}
    for i = 1, #d - ONTO + 1, ONTO do
        local of = lies[d[i]]
        if of and called[d[i + 5]] then
            of[d[i + 1]] = of[d[i + 1]] or {}
            table.insert(of[d[i + 1]], { x = d[i + 2], y = d[i + 3], kind = d[i + 4], name = called[d[i + 5]], gone = d[i + 4] == 0 })
        end
    end
    d = data.spots or {}
    for i = 1, #d - SPOT + 1, SPOT do
        local kind = KINDS[d[i]] or "spot"
        local look, along = d[i + 12], d[i + 7]
        local name = data.format == FORMAT and TURNED_NAMES[d[i + 11]] or nil
        if not name then
            if kind == "spot" then name = look >= 8 and "streak" or "drop" elseif kind == "wall" then name = "splash" else name = kind end
        end
        RB.Drops.restore(name, { tile = RB.tile(d[i + 3], d[i + 4], d[i + 5]), x = d[i + 1], y = d[i + 2], height = value(d[i + 6]), along = along, dx = d[i + 9],
            dy = d[i + 10], look = look, born = now - d[i + 13], appear = d[i + 14], dry = d[i + 15], wait = value(d[i + 16]), fade = value(d[i + 17]),
            wash = d[i + 18], dryAt = RB.rain, over = d[i + 19] == 1, small = value(d[i + 17]) ~= nil, onto = lies[1][floor((i - 1) / SPOT) + 1] })
    end
    d = data.faces or {}
    local faces = {}
    for i = 1, #d - FACE + 1, FACE do
        local axis = d[i + 4]
        local kind = KINDS[d[i]] or "spot"
        local number = floor((i - 1) / FACE) + 1
        faces[number] = RB.Faces.restore({ small = value(d[i + 23]) ~= nil, dryAt = RB.rain, kind = kind, tile = RB.tile(d[i + 1], d[i + 2], d[i + 3]), axis = axis, x = d[i + 5], y = d[i + 6], z = d[i + 7],
            bottom = d[i + 8], top = d[i + 9], from = value(d[i + 10]), to = value(d[i + 11]), wall = d[i + 12] == 1,
            rough = d[i + 13] == 1, alpha = d[i + 13] == 1 and 0.85 or 1, along = d[i + 14], across = d[i + 15], angle = d[i + 16], flip = d[i + 17],
            look = d[i + 18], born = now - d[i + 19], appear = d[i + 20], dry = d[i + 21], wait = value(d[i + 22]), fade = value(d[i + 23]), wash = d[i + 24],
            volume = d[i + 25], len = d[i + 26], run = d[i + 27] == 1, seed = d[i + 28], hang = d[i + 29] == 1, drip = d[i + 30] == 1, wait0 = 0 }, (kind == "run" or kind == "trail") and d[i + 16] > 0 and faces[d[i + 16]] or nil)
    end
    d = data.pools or {}
    for i = 1, #d - POOL + 1, POOL do
        RB.Pools.restore({ x = d[i], y = d[i + 1], z = d[i + 2], kind = POOL_KINDS[d[i + 3]] or "pool", shape = d[i + 4], flip = d[i + 5], dx = d[i + 6],
            dy = d[i + 7], scale = d[i + 8], born = now - d[i + 9], grow = d[i + 10], dry = d[i + 11], wash = d[i + 12], dryAt = RB.rain,
            mat = RB.MATERIALS[MATERIAL_NAMES[d[i + 13]] or "Concrete"], full = (d[i + 14] or 0) > 0 and d[i + 14] or nil,
            restored = true, onto = lies[2][floor((i - 1) / POOL) + 1] })
    end
end
