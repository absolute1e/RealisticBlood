-- The pictures of the mod and the geometry they are laid on. Every picture is a sheet: shapes side by side,
-- each in the frames of its erosion (see RB.stage). A sheet is drawn as quads with corners of our own
-- choice, so a shape can be turned, mirrored and scaled freely and lies on the floor or a wall in true perspective.
require "RealisticBlood/RB_Surfaces"

local RB = RealisticBlood
local Shapes = {}
RB.Shapes = Shapes

local floor, min, max, abs, cos, sin = math.floor, math.min, math.max, math.abs, math.cos, math.sin

---------------------------------------------------------------- sheets

-- count: shapes in the sheet. across: how many cells one row holds.
-- Width and height must be powers of two. The game keeps a picture in a texture whose sides are rounded up to one, and counts the parts of it from
-- there: of a sheet 1536 high it would show pieces of two neighbouring pictures, cut off along a straight line. tools/bench/sheets.py looks after it.
local function sheet(name, w, h, cellW, cellH, count)
    return { file = "media/textures/RB/RB_" .. name .. ".png", du = cellW / w, dv = cellH / h, across = floor(w / cellW), count = count }
end

Shapes.sheets = {
    spot = sheet("spot", 1024, 2048, 64, 64, 24),       -- Shapes.DROPS fell from above, Shapes.STREAKS flew in along +x
    dab = sheet("dab", 2048, 2048, 64, 64, 40),         -- blunt weapons: 0-11 round and oval drops, 12-23 with a tail along +x, 24-31 dust, 32-39 blots
    speck = sheet("speck", 2048, 2048, 128, 128, 12),   -- a scatter of fine dots, thinning out along +x
    burst = sheet("burst", 2048, 2048, 192, 96, 12),    -- what a whole hit leaves: a fan of blots and dots along +x
    spray = sheet("spray", 2048, 2048, 192, 96, 12),    -- thinner: what flies furthest
    wall = sheet("wall", 2048, 2048, 128, 128, 12),     -- dark middle, pale halo, blots and dots
    run = sheet("run", 256, 2048, 32, 128, 8),          -- short runs, those of test G
    tall = sheet("tall", 256, 2048, 32, 128, 8),        -- the same for long runs, in the colours of blood, made by tools/tall.py
    -- the fresh and the dry layer in one, for walls inside and outside: tools/faces.py
    wall_in = sheet("wall_in", 2048, 2048, 128, 128, 12), wall_out = sheet("wall_out", 2048, 2048, 128, 128, 12),
    spot_in = sheet("spot_in", 1024, 2048, 64, 64, 24), spot_out = sheet("spot_out", 1024, 2048, 64, 64, 24),
    speck_in = sheet("speck_in", 2048, 2048, 128, 128, 12), speck_out = sheet("speck_out", 2048, 2048, 128, 128, 12),
    run_out = sheet("run_out", 256, 2048, 32, 128, 8),
    mist = sheet("mist", 1024, 2048, 128, 128, 8),
    thread = sheet("thread", 512, 512, 64, 32, 8),
    long = sheet("long", 1024, 1024, 128, 64, 8),
    bits = sheet("bits", 256, 32, 32, 16, 16),
    flesh = sheet("flesh", 128, 32, 32, 32, 3),
}
local POOL_SHEETS = { pool = 4, rag = 3, soft = 3 }
for name, n in pairs(POOL_SHEETS) do
    for i = 0, n - 1 do Shapes.sheets[name .. i] = sheet(name .. "_" .. i, 1024, 1024, 128, 80, 3) end
end

-- The texture of a sheet, or nil while the game is still loading it in the background.
function Shapes.texture(s)
    if s.ready then return s.texture end
    if not s.texture then s.texture = getTexture(s.file) end
    if s.texture and s.texture:isReady() then
        s.ready = true
        return s.texture
    end
    return nil
end

-- What a hit needs at once is loaded when the game starts.
function Shapes.preload()
    for name, s in pairs(Shapes.sheets) do
        if not POOL_SHEETS[string.sub(name, 1, -2)] then Shapes.texture(s) end
    end
end

-- The two kinds of shapes in the sheet "spot". Saves know a mark by the number of its shape, so new ones only go to the end of a sheet.
Shapes.DROPS = { 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19 }
Shapes.STREAKS = { 8, 9, 10, 11, 12, 13, 14, 15, 20, 21, 22, 23 }

-- A number from 0 to n - 1 at random, but none of the last few that `memory` was asked for.
function Shapes.fresh(memory, n)
    local keep = min(4, floor(n / 3))
    local k = 0
    for _ = 1, 12 do
        k = ZombRand(n)
        local used = false
        for i = 1, keep do used = used or memory[i] == k end
        if not used then break end
    end
    for i = keep, 2, -1 do memory[i] = memory[i - 1] end
    memory[1] = k
    return k
end

-- Picks a shape of a sheet, or one of a list of its shapes.
function Shapes.pick(s, list)
    local of = list or s
    if not of.recent then of.recent = {} end
    local k = Shapes.fresh(of.recent, list and #list or s.count)
    return list and list[k + 1] or k
end

---------------------------------------------------------------- outlines of puddles
-- Circles along each puddle shape: distance from the wound along it, sideways, radius. In tiles.

Shapes.POOL_W, Shapes.POOL_H, Shapes.POOL_START = 1.16, 0.727, 0.05   -- size of a cell and where the wound is in it

Shapes.outlines = {
    pool = {
        { area = 0.188, { 0.04, -0.014, 0.032 }, { 0.17, -0.077, 0.082 }, { 0.3, -0.079, 0.161 }, { 0.431, -0.016, 0.1 }, { 0.561, -0.005, 0.082 }, { 0.691, 0.064, 0.175 }, { 0.821, 0.107, 0.14 }, { 0.952, 0.028, 0.035 } },
        { area = 0.156, { 0.04, 0.009, 0.025 }, { 0.166, 0.056, 0.038 }, { 0.292, 0.053, 0.078 }, { 0.418, 0.012, 0.085 }, { 0.543, 0.003, 0.031 }, { 0.669, -0.009, 0.086 }, { 0.795, -0.053, 0.121 }, { 0.921, -0.064, 0.041 } },
        { area = 0.197, { 0.04, -0.002, 0.033 }, { 0.163, -0.026, 0.05 }, { 0.287, -0.057, 0.114 }, { 0.41, -0.069, 0.17 }, { 0.533, -0.02, 0.054 }, { 0.656, 0.06, 0.105 }, { 0.78, 0.115, 0.161 }, { 0.903, 0.043, 0.052 } },
        { area = 0.204, { 0.04, -0.007, 0.026 }, { 0.161, -0.014, 0.051 }, { 0.282, 0.008, 0.164 }, { 0.403, 0.023, 0.175 }, { 0.524, -0.02, 0.092 }, { 0.645, -0.042, 0.105 }, { 0.766, -0.045, 0.122 }, { 0.887, -0.054, 0.069 } },
        { area = 0.185, { 0.04, -0.001, 0.035 }, { 0.16, -0.013, 0.053 }, { 0.28, -0.01, 0.138 }, { 0.4, -0.034, 0.147 }, { 0.52, -0.036, 0.065 }, { 0.639, 0.021, 0.084 }, { 0.759, 0.03, 0.113 }, { 0.879, 0.037, 0.089 } },
        { area = 0.222, { 0.04, 0.022, 0.047 }, { 0.162, 0.062, 0.076 }, { 0.284, 0.064, 0.169 }, { 0.407, 0.057, 0.153 }, { 0.529, 0.05, 0.078 }, { 0.651, 0.031, 0.122 }, { 0.773, 0.022, 0.163 }, { 0.895, -0.05, 0.061 } },
        { area = 0.220, { 0.04, 0.006, 0.036 }, { 0.167, 0.004, 0.056 }, { 0.294, -0.023, 0.141 }, { 0.421, -0.023, 0.131 }, { 0.547, 0.024, 0.07 }, { 0.674, 0.066, 0.145 }, { 0.801, 0.056, 0.227 }, { 0.928, 0.021, 0.092 } },
        { area = 0.177, { 0.04, 0.011, 0.033 }, { 0.164, 0.036, 0.055 }, { 0.289, 0.034, 0.081 }, { 0.413, 0.057, 0.098 }, { 0.538, 0.053, 0.068 }, { 0.662, -0.015, 0.143 }, { 0.787, -0.074, 0.171 }, { 0.911, -0.044, 0.06 } },
        { area = 0.169, { 0.04, -0.019, 0.031 }, { 0.161, -0.038, 0.051 }, { 0.282, -0.042, 0.118 }, { 0.404, -0.052, 0.149 }, { 0.525, -0.031, 0.087 }, { 0.646, 0.04, 0.067 }, { 0.767, 0.073, 0.091 }, { 0.888, 0.066, 0.127 } },
        { area = 0.220, { 0.04, 0.025, 0.039 }, { 0.171, 0.039, 0.063 }, { 0.302, -0.001, 0.175 }, { 0.433, 0.013, 0.149 }, { 0.565, 0.024, 0.081 }, { 0.696, -0.006, 0.103 }, { 0.827, -0.042, 0.138 }, { 0.958, -0.053, 0.074 } },
        { area = 0.202, { 0.04, -0.014, 0.042 }, { 0.159, -0.064, 0.055 }, { 0.278, -0.064, 0.076 }, { 0.397, -0.018, 0.141 }, { 0.516, -0.006, 0.097 }, { 0.635, -0.015, 0.086 }, { 0.754, 0.051, 0.204 }, { 0.873, 0.107, 0.189 } },
        { area = 0.195, { 0.04, 0.023, 0.039 }, { 0.164, 0.037, 0.056 }, { 0.288, 0.085, 0.11 }, { 0.411, 0.095, 0.165 }, { 0.535, -0.019, 0.109 }, { 0.659, -0.069, 0.11 }, { 0.783, -0.069, 0.158 }, { 0.907, -0.079, 0.099 } },
    },
    rag = {
        { area = 0.069, { 0.04, -0.014, 0.019 }, { 0.165, -0.019, 0.037 }, { 0.289, -0.048, 0.108 }, { 0.414, -0.067, 0.119 }, { 0.539, -0.038, 0.042 }, { 0.663, 0.015, 0.078 }, { 0.788, 0.043, 0.163 }, { 0.912, 0.027, 0.088 } },
        { area = 0.053, { 0.04, 0.022, 0.033 }, { 0.167, 0.047, 0.076 }, { 0.294, 0.106, 0.164 }, { 0.421, 0.087, 0.121 }, { 0.547, 0.021, 0.071 }, { 0.674, -0.042, 0.074 }, { 0.801, -0.049, 0.087 }, { 0.928, -0.013, 0.066 } },
        { area = 0.050, { 0.04, -0.021, 0.024 }, { 0.17, -0.044, 0.051 }, { 0.3, -0.065, 0.121 }, { 0.43, -0.103, 0.123 }, { 0.56, -0.04, 0.064 }, { 0.691, 0.03, 0.075 }, { 0.821, 0.051, 0.091 }, { 0.951, 0.086, 0.055 } },
        { area = 0.066, { 0.04, -0.004, 0.022 }, { 0.171, 0.021, 0.052 }, { 0.303, 0.051, 0.127 }, { 0.434, 0.006, 0.108 }, { 0.565, -0.011, 0.059 }, { 0.697, -0.027, 0.12 }, { 0.828, -0.071, 0.101 }, { 0.959, -0.068, 0.036 } },
        { area = 0.080, { 0.04, -0.026, 0.016 }, { 0.167, -0.063, 0.039 }, { 0.295, -0.06, 0.102 }, { 0.422, -0.07, 0.148 }, { 0.549, -0.007, 0.065 }, { 0.676, 0.07, 0.158 }, { 0.804, 0.074, 0.246 }, { 0.931, 0.045, 0.062 } },
        { area = 0.060, { 0.04, 0, 0.021 }, { 0.169, 0.034, 0.051 }, { 0.297, 0.061, 0.135 }, { 0.426, 0.054, 0.114 }, { 0.555, 0.043, 0.056 }, { 0.684, 0.02, 0.111 }, { 0.812, -0.065, 0.133 }, { 0.941, -0.093, 0.044 } },
        { area = 0.070, { 0.04, -0.023, 0.027 }, { 0.166, -0.041, 0.05 }, { 0.292, -0.04, 0.12 }, { 0.418, -0.072, 0.116 }, { 0.544, -0.073, 0.069 }, { 0.67, -0.017, 0.123 }, { 0.796, 0.019, 0.162 }, { 0.922, 0.036, 0.052 } },
        { area = 0.071, { 0.04, 0.021, 0.033 }, { 0.169, 0.076, 0.063 }, { 0.297, 0.051, 0.176 }, { 0.426, 0.028, 0.146 }, { 0.554, 0.032, 0.074 }, { 0.683, 0.006, 0.106 }, { 0.811, -0.037, 0.121 }, { 0.94, -0.054, 0.047 } },
        { area = 0.064, { 0.04, -0.011, 0.018 }, { 0.164, -0.066, 0.024 }, { 0.289, -0.069, 0.053 }, { 0.413, -0.021, 0.122 }, { 0.538, 0.017, 0.08 }, { 0.662, 0.052, 0.122 }, { 0.787, 0.105, 0.156 }, { 0.911, 0.068, 0.065 } },
    },
    soft = {
        { area = 0.184, { 0.04, -0.013, 0.031 }, { 0.168, -0.056, 0.056 }, { 0.296, -0.051, 0.139 }, { 0.424, -0.034, 0.11 }, { 0.552, -0.033, 0.069 }, { 0.68, -0.042, 0.137 }, { 0.808, 0, 0.15 }, { 0.936, 0.057, 0.046 } },
        { area = 0.148, { 0.04, 0.024, 0.018 }, { 0.161, 0.07, 0.024 }, { 0.281, 0.005, 0.06 }, { 0.402, -0.034, 0.128 }, { 0.523, 0.027, 0.078 }, { 0.644, -0.038, 0.088 }, { 0.764, -0.081, 0.181 }, { 0.885, -0.036, 0.112 } },
        { area = 0.218, { 0.04, -0.02, 0.021 }, { 0.165, -0.079, 0.055 }, { 0.29, -0.064, 0.15 }, { 0.415, -0.03, 0.141 }, { 0.54, -0, 0.091 }, { 0.665, 0.007, 0.147 }, { 0.79, 0.011, 0.233 }, { 0.915, 0.049, 0.119 } },
        { area = 0.162, { 0.04, 0.013, 0.022 }, { 0.171, 0.032, 0.054 }, { 0.302, 0.038, 0.159 }, { 0.433, 0.045, 0.129 }, { 0.564, -0.003, 0.08 }, { 0.695, -0.045, 0.096 }, { 0.826, -0.028, 0.109 }, { 0.958, -0.023, 0.064 } },
        { area = 0.110, { 0.04, -0.011, 0.018 }, { 0.16, -0.052, 0.026 }, { 0.281, -0.042, 0.068 }, { 0.401, -0.022, 0.112 }, { 0.522, -0.051, 0.051 }, { 0.642, -0.031, 0.057 }, { 0.763, 0.044, 0.135 }, { 0.883, 0.057, 0.089 } },
        { area = 0.152, { 0.04, 0.005, 0.024 }, { 0.164, 0.064, 0.041 }, { 0.289, 0.082, 0.071 }, { 0.413, 0.022, 0.108 }, { 0.537, -0.036, 0.08 }, { 0.662, -0.054, 0.108 }, { 0.786, -0.085, 0.179 }, { 0.91, -0.071, 0.094 } },
        { area = 0.173, { 0.04, -0.003, 0.026 }, { 0.162, -0.002, 0.048 }, { 0.284, -0.043, 0.13 }, { 0.407, -0.081, 0.109 }, { 0.529, -0.033, 0.065 }, { 0.651, 0.035, 0.142 }, { 0.773, 0.034, 0.182 }, { 0.895, 0.045, 0.084 } },
        { area = 0.214, { 0.04, 0.008, 0.019 }, { 0.169, 0.04, 0.042 }, { 0.298, 0.063, 0.147 }, { 0.427, 0.051, 0.154 }, { 0.557, -0, 0.06 }, { 0.686, -0.047, 0.119 }, { 0.815, -0.064, 0.213 }, { 0.944, -0.079, 0.095 } },
        { area = 0.145, { 0.04, -0.008, 0.017 }, { 0.168, -0.02, 0.034 }, { 0.296, -0.055, 0.071 }, { 0.424, -0.063, 0.092 }, { 0.553, 0, 0.043 }, { 0.681, 0.056, 0.128 }, { 0.809, 0.047, 0.152 }, { 0.937, 0.026, 0.04 } },
    },
}

---------------------------------------------------------------- polygons
-- A polygon is cut with straight lines. It holds its corners as p, q (a plane of our choice) and u, v (the
-- place in the picture). The few tables here are used over and over.

local function newPolygon() return { n = 0, p = {}, q = {}, u = {}, v = {} } end
local shape, tilePart, band, spare = newPolygon(), newPolygon(), newPolygon(), newPolygon()

local function push(poly, p, q, u, v)
    local n = poly.n + 1
    poly.n = n
    poly.p[n], poly.q[n], poly.u[n], poly.v[n] = p, q, u, v
end

-- Keeps the part of a polygon where a * p + b * q <= c.
local function cut(from, to, a, b, c)
    to.n = 0
    local n = from.n
    if n < 3 then return end
    local P, Q, U, V = from.p, from.q, from.u, from.v
    local j = n
    local dj = a * P[j] + b * Q[j] - c
    for i = 1, n do
        local di = a * P[i] + b * Q[i] - c
        if (di < 0) ~= (dj < 0) then
            local t = dj / (dj - di)
            push(to, P[j] + (P[i] - P[j]) * t, Q[j] + (Q[i] - Q[j]) * t, U[j] + (U[i] - U[j]) * t, V[j] + (V[i] - V[j]) * t)
        end
        if di <= 0 then push(to, P[i], Q[i], U[i], V[i]) end
        j, dj = i, di
    end
end

-- The rectangle p0..p1, q0..q1 of a polygon.
local function cutBox(from, to, p0, p1, q0, q1)
    cut(from, spare, 1, 0, p1)
    cut(spare, to, -1, 0, -p0)
    cut(to, spare, 0, 1, q1)
    cut(spare, to, 0, -1, -q0)
end

local function set(poly, p, q, along, across, dx, dy, flip)
    -- along = half the length in the direction (dx, dy), across = half the width
    local ax, ay = dx * along, dy * along
    local bx, by = -dy * across * flip, dx * across * flip
    poly.n = 0
    push(poly, p - ax - bx, q - ay - by, 0, 0)
    push(poly, p + ax - bx, q + ay - by, 1, 0)
    push(poly, p + ax + bx, q + ay + by, 1, 1)
    push(poly, p - ax + bx, q - ay + by, 0, 1)
end

-- Images of a picture without what lies in a rectangle of the map, given in pixels.
function Shapes.without(pieces, x0, x1, y0, y1)
    local list = {}
    local function keep(p)
        if band.n < 3 then return end
        local P, Q, U, V = band.p, band.q, band.u, band.v
        local size = 0
        for i = 1, band.n do
            local k = i % band.n + 1
            size = size + P[i] * Q[k] - P[k] * Q[i]
        end
        if abs(size) < 6 then return end      -- three pixels
        local i = 2
        while i < band.n do
            local k, l = i + 1, min(band.n, i + 2)
            list[#list + 1] = { tile = p.tile, x = p.x, y = p.y, z = p.z, axis = p.axis, late = p.late, hole = p.hole, mark = p.mark,
                x1 = P[1], y1 = Q[1], x2 = P[i], y2 = Q[i], x3 = P[k], y3 = Q[k], x4 = P[l], y4 = Q[l],
                u1 = U[1], v1 = V[1], u2 = U[i], v2 = V[i], u3 = U[k], v3 = V[k], u4 = U[l], v4 = V[l] }
            i = i + 2
        end
    end
    for i = 1, #pieces do
        local p = pieces[i]
        if max(max(p.x1, p.x2), max(p.x3, p.x4)) <= x0 or min(min(p.x1, p.x2), min(p.x3, p.x4)) >= x1
            or max(max(p.y1, p.y2), max(p.y3, p.y4)) <= y0 or min(min(p.y1, p.y2), min(p.y3, p.y4)) >= y1 then list[#list + 1] = p
        else
            shape.n = 0
            push(shape, p.x1, p.y1, p.u1, p.v1)
            push(shape, p.x2, p.y2, p.u2, p.v2)
            push(shape, p.x3, p.y3, p.u3, p.v3)
            push(shape, p.x4, p.y4, p.u4, p.v4)
            cut(shape, band, 1, 0, x0)
            keep(p)
            cut(shape, band, -1, 0, -x1)
            keep(p)
            cutBox(shape, band, x0, x1, -99999999, y0)
            keep(p)
            cutBox(shape, band, x0, x1, y1, 99999999)
            keep(p)
        end
    end
    return list
end

---------------------------------------------------------------- pieces
-- A quad has one depth for all of it, while the floor under it slopes away from the camera and a wall comes
-- closer. So a large mark is cut into strips of nearly equal depth, and each lies just above its nearest
-- point: enough to be seen, and too little to show through bodies and walls.

local STRIP = 0.3
local WALL_STRIP = 0.75   -- on a wall nothing but furniture can stand in front of it
local ABOVE = 0.015
-- In the depth maps of the game the face of a wall is up to 0.15 (counted as x + y + 2z) nearer to the camera than the edge of its tile, a window up to
-- 0.35. With less than that the near side of every strip sinks into the wall: a pale line across the blood.
local ON_WALL, ON_WINDOW = 0.1, 0.2

local function nearest(poly, a, b)
    local low, high = 99999999, -99999999
    for i = 1, poly.n do
        local d = a * poly.p[i] + b * poly.q[i]
        if d < low then low = d end
        if d > high then high = d end
    end
    return low, high
end

-- place(p, q) gives the point in the world.
local function addQuads(list, poly, tile, place, least, above)
    local n = poly.n
    if n < 3 then return end
    local P, Q, U, V = poly.p, poly.q, poly.u, poly.v
    local X, Y = {}, {}
    local sx, sy, sz, high = 0, 0, 0, -99999999
    for i = 1, n do
        local x, y, z = place(P[i], Q[i])
        X[i], Y[i] = (x - y) * 64, (x + y) * 32 - z * 192
        sx, sy, sz = sx + x, sy + y, sz + z
        high = max(high, x + y + 2 * z)
    end
    sx, sy, sz = sx / n, sy / n, sz / n
    local lift = max(least, (high - sx - sy - 2 * sz) / 2 + (above or ABOVE))
    local i = 2
    while i < n do
        local k = i + 1
        local l = min(n, i + 2)
        list[#list + 1] = {
            tile = tile, x = sx + lift, y = sy + lift, z = sz,
            x1 = X[1], y1 = Y[1], x2 = X[i], y2 = Y[i], x3 = X[k], y3 = Y[k], x4 = X[l], y4 = Y[l],
            u1 = U[1], v1 = V[1], u2 = U[i], v2 = V[i], u3 = U[k], v3 = V[k], u4 = U[l], v4 = V[l],
        }
        i = i + 2
    end
end

local function addStrips(list, poly, a, b, tile, place, least, strip, above)
    local low, high = nearest(poly, a, b)
    local n = max(1, math.ceil((high - low) / (strip or STRIP) - 0.05))
    if n == 1 then
        addQuads(list, poly, tile, place, least, above)
        return
    end
    local step = (high - low) / n
    for i = 1, n do
        cut(poly, spare, a, b, low + step * i)
        cut(spare, band, -a, -b, -(low + step * (i - 1)))
        addQuads(list, band, tile, place, least, above)
    end
end

-- True if blood can lie on both sides of the border of two neighbouring tiles.
local function open(a, b)
    return b.solid and not (b.box and b.box.closed) and not RB.blocked(a, b)
end

-- True if blood can get from one tile to another over the floor. The tiles are at most a few steps apart.
function Shapes.reach(home, tx, ty)
    if not home.solid then return false end
    local dx, dy = tx - home.x, ty - home.y
    if dx == 0 and dy == 0 then return true end
    for first = 1, 2 do
        local tile, x, y, ok = home, home.x, home.y, true
        while ok and (x ~= tx or y ~= ty) do
            if x ~= tx and (first == 1 or y == ty) then x = x + (dx > 0 and 1 or -1) else y = y + (dy > 0 and 1 or -1) end
            local other = RB.tile(x, y, home.z)
            ok = open(tile, other)
            tile = other
        end
        if ok then return true end
    end
    return false
end

local EDGE = 0.05   -- how far blood on the floor stays away from a wall

local ground = nil
local function onFloor(x, y) return x, y, RB.floorHeight(ground, x, y) end
local lying = 0
local function onTop(x, y) return x, y, lying end

-- True if nothing stands between a tile and all the others of a small area, and the floor there is flat.
local function isOpen(home, x0, x1, y0, y1)
    for y = y0, y1 do
        for x = x0, x1 do
            local tile = RB.tile(x, y, home.z)
            if not tile.solid or tile.stairs or tile.box and not tile.box.light or not Shapes.reach(home, x, y) then return false end
            if x > x0 and RB.blocked(tile, RB.tile(x - 1, y, home.z)) or y > y0 and RB.blocked(tile, RB.tile(x, y - 1, home.z)) then return false end
        end
    end
    return true
end

-- Lays a picture on the floor around (x, y). home: the tile the blood comes from; what cannot be reached
-- from there, behind a wall or under furniture, stays clean. height: lies on furniture at that height.
function Shapes.onFloor(home, x, y, along, across, dx, dy, flip, height)
    local list = {}
    set(shape, x, y, along, across, dx, dy, flip)
    if height then
        lying = height
        cutBox(shape, tilePart, home.x + 0.1, home.x + 0.9, home.y + 0.1, home.y + 0.9)
        addStrips(list, tilePart, 1, 1, home, onTop, 0.1)
        return list
    end
    local x0, x1 = nearest(shape, 1, 0)
    local y0, y1 = nearest(shape, 0, 1)
    if isOpen(home, floor(x0), floor(x1 + 0.3), floor(y0), floor(y1 + 0.3)) then
        ground = home
        addStrips(list, shape, 1, 1, home, onFloor, 0.02)
        return list
    end
    for ty = floor(y0), floor(y1) do
        for tx = floor(x0), floor(x1) do
            local tile = RB.tile(tx, ty, home.z)
            if tile.solid and Shapes.reach(home, tx, ty) then
                local z = home.z
                cutBox(shape, tilePart,
                    tx + (x0 < tx + EDGE and RB.blocked(tile, RB.tile(tx - 1, ty, z)) and EDGE or 0),
                    tx + 1 - (x1 > tx + 1 - EDGE and RB.blocked(tile, RB.tile(tx + 1, ty, z)) and EDGE or 0),
                    ty + (y0 < ty + EDGE and RB.blocked(tile, RB.tile(tx, ty - 1, z)) and EDGE or 0),
                    ty + 1 - (y1 > ty + 1 - EDGE and RB.blocked(tile, RB.tile(tx, ty + 1, z)) and EDGE or 0))
                ground = tile
                addStrips(list, tilePart, 1, 1, tile, onFloor, 0.02)
            end
        end
    end
    return list
end

-- The same for a puddle where rugs lie: what is beside them and what is on them, as two lists. Nil if there is no rug.
function Shapes.onRugs(home, x, y, along, across, dx, dy, flip)
    set(shape, x, y, along, across, dx, dy, flip)
    local x0, x1 = nearest(shape, 1, 0)
    local y0, y1 = nearest(shape, 0, 1)
    local any = false
    for ty = floor(y0), floor(y1) do
        for tx = floor(x0), floor(x1) do any = any or RB.tile(tx, ty, home.z).rug ~= nil end
    end
    if not any then return nil end
    local beside, on = {}, {}
    local function part(list, tile, a, b, c, d)
        if b <= a or d <= c then return end
        cutBox(shape, tilePart, a, b, c, d)
        addStrips(list, tilePart, 1, 1, tile, onFloor, 0.02)
    end
    for ty = floor(y0), floor(y1) do
        for tx = floor(x0), floor(x1) do
            local tile = RB.tile(tx, ty, home.z)
            if tile.solid and Shapes.reach(home, tx, ty) then
                local z = home.z
                local a = tx + (x0 < tx + EDGE and RB.blocked(tile, RB.tile(tx - 1, ty, z)) and EDGE or 0)
                local b = tx + 1 - (x1 > tx + 1 - EDGE and RB.blocked(tile, RB.tile(tx + 1, ty, z)) and EDGE or 0)
                local c = ty + (y0 < ty + EDGE and RB.blocked(tile, RB.tile(tx, ty - 1, z)) and EDGE or 0)
                local d = ty + 1 - (y1 > ty + 1 - EDGE and RB.blocked(tile, RB.tile(tx, ty + 1, z)) and EDGE or 0)
                ground = tile
                local r = tile.rug
                if r then
                    local ra, rb, rc, rd = max(a, tx + r[1]), min(b, tx + r[2]), max(c, ty + r[3]), min(d, ty + r[4])
                    part(on, tile, ra, rb, rc, rd)
                    part(beside, tile, a, ra, c, d)
                    part(beside, tile, rb, b, c, d)
                    part(beside, tile, ra, rb, c, rc)
                    part(beside, tile, ra, rb, rd, d)
                else part(beside, tile, a, b, c, d) end
            end
        end
    end
    return beside, on
end

-- An upright picture of the floor (RB_Floor) as a few level bands that lie on open, flat ground. (left, top): its upper left corner on the map in
-- pixels, (u, v): its place in the sheet, all in pixels. size: of the sheet. Nil if there is a wall, furniture or an edge under it.
local BAND = 16      -- height of a band in pixels, half a tile of depth
function Shapes.picture(tile, left, top, w, h, u, v, size)
    local flat = top + tile.z * 192
    local x0, x1 = (left / 64 + flat / 32) / 2, ((left + w) / 64 + (flat + h) / 32) / 2
    local y0, y1 = (flat / 32 - (left + w) / 64) / 2, ((flat + h) / 32 - left / 64) / 2
    if not isOpen(tile, floor(x0), floor(x1), floor(y0), floor(y1)) then return nil end
    local list = {}
    local n = max(1, floor(h / BAND + 0.5))
    for i = 1, n do
        local a, b = h * (i - 1) / n, h * i / n
        local X, near, far = (left + w / 2) / 64, (flat + b) / 32, (flat + a) / 32
        local lift = (near - far) / 4 + ABOVE
        local x, y = (X + (near + far) / 2) / 2 + lift, ((near + far) / 2 - X) / 2 + lift
        list[i] = { tile = tile, x = x, y = y, z = tile.z, x1 = left, y1 = top + a, x2 = left + w, y2 = top + a, x3 = left + w, y3 = top + b, x4 = left, y4 = top + b,
            u1 = u / size, v1 = (v + a) / size, u2 = (u + w) / size, v2 = (v + a) / size, u3 = (u + w) / size, v3 = (v + b) / size, u4 = u / size, v4 = (v + b) / size }
    end
    return list
end

local METRES = 2.45   -- in one floor level
Shapes.METRES = METRES

local plane = 0

-- The wall of a tile on its west side (axis 1) or north side (axis 2): what stands there if blood can lie on it, or nil.
local function wallOf(tile, axis)
    local edge = RB.edge(tile, RB.tile(tile.x - (axis == 1 and 1 or 0), tile.y - (axis == 1 and 0 or 1), tile.z))
    if edge and edge.wall and not edge.mesh then return edge end
    return nil
end

-- A wall as if it were unrolled into one plane. u is the place along the wall the mark was made on; each part of it, one tile long, is found by its number, counted from
-- there. Around a corner the wall goes on with the other axis: of two walls that meet, both are seen if one looks south and the other east.
-- Gives tile, axis, and how a place u on it is found: along = sign * u + shift, plane: where the wall stands. Nil where the wall ends.
-- outer: the last step went around an outer corner.
local part = { tile = nil, axis = 0, sign = 1, shift = 0, plane = 0, edge = nil, outer = false }
local function partOf(tile, axis, plane, number)
    local start = axis == 1 and tile.y or tile.x
    part.tile, part.axis, part.sign, part.shift, part.plane, part.edge, part.outer = tile, axis, 1, 0, plane, wallOf(tile, axis), false
    if not part.edge then return nil end
    local step = number > 0 and 1 or -1
    for k = step, number, step do
        local now, way = part.tile, part.axis
        part.outer = false
        local to = way == 1 and now.y or now.x
        -- which end of this part the unrolled wall goes on at
        local up = (part.sign > 0) == (step > 0)
        local straight = RB.tile(now.x + (way == 2 and (up and 1 or -1) or 0), now.y + (way == 1 and (up and 1 or -1) or 0), now.z)
        local u = start + (step > 0 and k or k + 1)      -- the edge between the two parts
        local inside = part.plane - (way == 1 and now.x or now.y)     -- how far the face is off the edge of the tile
        if not up and wallOf(now, 3 - way) then
            -- into a corner: the other wall of the same tile
            part.axis, part.plane = 3 - way, to + inside
            part.sign, part.shift = -part.sign, (way == 1 and now.y or now.x)
            part.shift = (part.axis == 1 and now.y or now.x) - part.sign * u
        elseif wallOf(straight, way) and not (up and RB.edge(now, straight)) then part.tile = straight
        elseif up and not RB.edge(now, straight) then
            -- around an outer corner
            local other = RB.tile(now.x + (way == 2 and 1 or -1), now.y + (way == 2 and -1 or 1), now.z)
            if not wallOf(other, 3 - way) then return nil end
            part.tile, part.axis, part.plane, part.outer = other, 3 - way, to + 1 + inside, true
            part.sign = -part.sign
            part.shift = (part.axis == 1 and other.y or other.x) + 1 - part.sign * u
        else return nil end
        part.edge = wallOf(part.tile, part.axis)
    end
    return part
end

-- The same for one place u: the tile and the axis of the wall there, x and y. Nil if there is no wall.
function Shapes.wallAt(tile, axis, x, y, u)
    local start = axis == 1 and tile.y or tile.x
    local w = partOf(tile, axis, axis == 1 and x or y, floor(u) - start)
    if not w then return nil end
    local along = w.sign * u + w.shift
    return w.tile, w.axis, w.axis == 1 and w.plane or along, w.axis == 1 and along or w.plane
end

local sign, shift = 1, 0
local OFF = 0.035
local function lookingEast(p, q) return plane, sign * p + shift, q / METRES end
local function lookingSouth(p, q) return sign * p + shift, plane, q / METRES end

-- One part of a picture on a wall, between the places u0 and u1 and the heights low and high.
local function addPart(list, tile, axis, u0, u1, low, high, above, late, hole)
    cutBox(shape, tilePart, u0, u1, low * METRES, high * METRES)
    if tilePart.n < 3 then return end
    local from = #list
    -- What covers a place on a wall in the picture stands further in front of it the higher the place is: at the height z a body that lies there is 4z nearer to the
    -- camera. So only blood near the floor has to be cut into strips; higher up one piece is enough, and each piece costs a draw call.
    local lowest = 99999999
    for i = 1, tilePart.n do lowest = min(lowest, tilePart.q[i]) end
    local strip = max(WALL_STRIP, 3.5 * (lowest / METRES - tile.z))
    addStrips(list, tilePart, sign, 2 / METRES, tile, axis == 1 and lookingEast or lookingSouth, 0.05, strip, above)
    for i = from + 1, #list do list[i].axis, list[i].late, list[i].hole = axis, late, hole end
end

-- Lays a picture on a face that looks east (axis 1, x is fixed) or south (axis 2, y is fixed). u: place along
-- the face in tiles, z: height in levels; along and across are in metres. m: wall, and for other things from, to, bottom, top (ends of the face).
-- On a wall it goes on over the edges of the tiles, around corners, over the frames of windows and over their glass. Only an empty window has nothing to lie on.
-- Pieces that belong to a window have late = true: the game draws windows after the rest of the world, and their blood has to come after them.
function Shapes.onWall(tile, axis, x, y, z, along, across, angle, flip, m)
    local list = {}
    local u = axis == 1 and y or x
    set(shape, u, z * METRES, along, across, cos(angle), sin(angle), flip)
    if not m.wall then
        plane, sign, shift = axis == 1 and x or y, 1, 0
        addPart(list, tile, axis, m.from or -99999999, m.to or 99999999, m.bottom, m.top or 99, ON_WALL)
        return list
    end
    local low, high = nearest(shape, 1, 0)
    local start = axis == 1 and tile.y or tile.x
    local wall = axis == 1 and x or y
    -- Where the wall is plain and straight, the parts on neighbouring tiles make one picture as well: `whole`. It is drawn as long as those tiles have the same light and none of
    -- them is cut away (RB_Render).
    local tiles, highest = {}, nil
    for number = floor(low) - start, floor(high) - start do
        local w = tiles and partOf(tile, axis, wall, number)
        if w and w.axis == axis and w.sign == 1 and w.shift == 0 and not w.outer and not w.edge.hole and (highest or w.edge.top) == w.edge.top then
            tiles[#tiles + 1], highest = w.tile, w.edge.top
        else tiles = nil end
    end
    if tiles and #tiles > 1 then
        local whole = {}
        plane, sign, shift = wall, 1, 0
        addPart(whole, tile, axis, floor(low), floor(high) + 1, tile.z, tile.z + min(0.97, highest), ON_WALL, false, nil)
        list.whole, list.tiles = whole, tiles
    end
    for number = floor(low) - start, floor(high) - start do
        -- blood lies a little in front of the wall: at an outer corner both sides reach that much further, or the edge between them stays clean
        local over0, over1 = 0, 0
        if number >= 0 and number < floor(high) - start then
            local w = partOf(tile, axis, wall, number + 1)
            if w and w.outer then over1 = OFF end
        end
        if number <= 0 and number > floor(low) - start then
            local w = partOf(tile, axis, wall, number - 1)
            if w and w.outer then over0 = OFF end
        end
        local w = partOf(tile, axis, wall, number)
        if w then
            if w.outer and number > 0 then over0 = OFF elseif w.outer then over1 = OFF end
            plane, sign, shift = w.plane, w.sign, w.shift
            local on, way, edge = w.tile, w.axis, w.edge
            local u0, u1, bottom, top = start + number - over0, start + number + 1 + over1, on.z, on.z + min(0.97, edge.top)
            local hole = edge.hole
            local above = hole and ON_WINDOW or ON_WALL
            if hole ~= "open" then addPart(list, on, way, u0, u1, bottom, top, above, hole ~= nil, hole)
            else
                local side = RB.HOLE_SIDE
                addPart(list, on, way, u0, u1, bottom, on.z + RB.HOLE_LOW, above, true, hole)
                addPart(list, on, way, u0, u1, on.z + RB.HOLE_HIGH, top, above, true, hole)
                addPart(list, on, way, u0, u0 + side, on.z + RB.HOLE_LOW, on.z + RB.HOLE_HIGH, above, true, hole)
                addPart(list, on, way, u1 - side, u1, on.z + RB.HOLE_LOW, on.z + RB.HOLE_HIGH, above, true, hole)
            end
        end
    end
    return list
end
