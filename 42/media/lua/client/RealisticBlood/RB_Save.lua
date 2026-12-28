-- Keeps the blood in the save: puddles with their stage of growth, marks on floors and walls.
-- Everything is written as plain numbers into the save's mod data when the game saves.
require "RealisticBlood/RB_Wounds"

local RB = RealisticBlood
local Save = {}
RB.Save = Save

local floor = math.floor
local FORMAT = 1

local MATERIAL_NAMES = { "Ceramic", "Metal", "Wood", "Concrete", "Carpet", "Grass", "Dirt", "Gravel", "Sand", "Snow" }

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

local CELL, SPOT, FACE, POOL = 9, 15, 22, 8

function Save.write()
    if not ready then return end
    local data = ModData.getOrCreate("RealisticBlood")
    local cells, spots, faces, pools = {}, {}, {}, {}
    local lastId = 1
    local n = 0
    local function put(list, v)
        n = n + 1
        list[n] = v
    end
    local function cell(c, v, s)
        put(cells, c.cx) put(cells, c.cy) put(cells, c.tz) put(cells, short(v)) put(cells, short(s))
        put(cells, age(c.born)) put(cells, short(c.wash)) put(cells, c.id) put(cells, 0)
        if c.id > lastId then lastId = c.id end
    end
    local wet, waiting = RB.Fluid.wet(), RB.Fluid.waiting()
    for i = 1, #wet do cell(wet[i], wet[i].v, wet[i].s) end
    for i = 1, #waiting do cell(waiting[i], waiting[i].v, waiting[i].s) end
    n = 0
    local list = RB.Drops.spots()
    for i = 1, #list do
        local s = list[i]
        if not s.cloud then
            put(spots, short(s.x)) put(spots, short(s.y)) put(spots, short(s.z))
            put(spots, s.tile.x) put(spots, s.tile.y) put(spots, s.tile.z)
            put(spots, age(s.born)) put(spots, short(s.wash)) put(spots, short(s.scale)) put(spots, bit(s.flesh))
            put(spots, s.mat and materialIndex(s.mat) or 0) put(spots, bit(s.long)) put(spots, s.dir)
            put(spots, short(s.stretch)) put(spots, s.look + (s.onObject and 10 or 0))
        end
    end
    n = 0
    list = RB.Faces.marks()
    for i = 1, #list do
        local m = list[i]
        put(faces, m.tile.x) put(faces, m.tile.y) put(faces, m.tile.z) put(faces, m.axis)
        put(faces, short(m.x)) put(faces, short(m.y)) put(faces, short(m.z)) put(faces, short(m.u)) put(faces, short(m.bottom))
        put(faces, short(m.size)) put(faces, short(m.volume)) put(faces, short(m.len)) put(faces, bit(m.run))
        put(faces, short(m.seed)) put(faces, bit(m.rough)) put(faces, bit(m.wall)) put(faces, bit(m.drip)) put(faces, bit(m.hang))
        put(faces, m.long and m.dir + 1 or 0) put(faces, m.look) put(faces, age(m.born)) put(faces, short(m.wash))
    end
    n = 0
    list = RB.Wounds.pools()
    for i = 1, #list do
        local p = list[i]
        put(pools, short(p.x)) put(pools, short(p.y)) put(pools, p.z) put(pools, short(p.volume)) put(pools, short(p.given))
        put(pools, short(p.age)) put(pools, short(p.time)) put(pools, p.id)
        if p.id > lastId then lastId = p.id end
    end
    data.format, data.lastId, data.cellsPerTile = FORMAT, lastId, RB.Fluid.N
    data.cells, data.spots, data.faces, data.pools = cells, spots, faces, pools
end

function Save.read()
    ready = true
    local data = ModData.getOrCreate("RealisticBlood")
    -- A save from before this version simply has nothing to put back.
    if data.format ~= FORMAT then return end
    local now = RB.now
    if data.cells and data.cellsPerTile == RB.Fluid.N then
        local d, records = data.cells, {}
        for i = 1, #d - CELL + 1, CELL do
            records[#records + 1] = { cx = d[i], cy = d[i + 1], tz = d[i + 2], v = d[i + 3], s = d[i + 4], born = now - d[i + 5],
                wash = d[i + 6], id = d[i + 7] }
        end
        RB.Fluid.restore(records, data.lastId or 1)
    end
    local d = data.spots or {}
    for i = 1, #d - SPOT + 1, SPOT do
        local look, onObject = d[i + 14], false
        if look >= 10 then look, onObject = look - 10, true end
        RB.Drops.restore({ x = d[i], y = d[i + 1], z = d[i + 2], tile = RB.tile(d[i + 3], d[i + 4], d[i + 5]), born = now - d[i + 6],
            wash = d[i + 7], scale = d[i + 8], flesh = d[i + 9] == 1, mat = RB.MATERIALS[MATERIAL_NAMES[d[i + 10]] or ""],
            long = d[i + 11] == 1, dir = d[i + 12], stretch = d[i + 13], look = look, onObject = onObject })
    end
    d = data.faces or {}
    for i = 1, #d - FACE + 1, FACE do
        RB.Faces.restore({ tile = RB.tile(d[i], d[i + 1], d[i + 2]), axis = d[i + 3], x = d[i + 4], y = d[i + 5], z = d[i + 6], u = d[i + 7],
            bottom = d[i + 8], size = d[i + 9], volume = d[i + 10], len = d[i + 11], run = d[i + 12] == 1, seed = d[i + 13],
            rough = d[i + 14] == 1, wall = d[i + 15] == 1, drip = d[i + 16] == 1, hang = d[i + 17] == 1, long = d[i + 18] > 0,
            dir = d[i + 18] > 0 and d[i + 18] - 1 or 0, look = d[i + 19], born = now - d[i + 20], wash = d[i + 21], wait = 0 })
    end
    d = data.pools or {}
    for i = 1, #d - POOL + 1, POOL do
        RB.Wounds.restorePool({ x = d[i], y = d[i + 1], z = d[i + 2], volume = d[i + 3], given = d[i + 4], age = d[i + 5], time = d[i + 6],
            id = d[i + 7] })
    end
end
