-- What flies out of a wound. Three layers:
--   1. mist: a soft see-through cloud behind the target that grows, tears from its edges and is gone within a second;
--   2. threads: thin dark strings that shoot out like twigs, stretch, tear into bits and fall;
--   3. drops, and the marks the blood leaves on the floor and on a wall behind.
-- One hit on one target is one effect with a fixed number of particles and one to three large marks.
require "RealisticBlood/RB_Particles"

local RB = RealisticBlood
local Shapes, Path, Drops, Faces = RB.Shapes, RB.Path, RB.Drops, RB.Faces
local Effects = {}
RB.Effects = Effects

local floor, sin, cos, atan2, sqrt, min, max = math.floor, math.sin, math.cos, math.atan2, math.sqrt, math.min, math.max
local PI = math.pi

local HEAD = 20   -- height of a head on the screen in pixels, at zoom 1

local function whole(n) return floor(n + RB.rnd(0, 1)) end

-- Particles this hit may still make, and the tile the target stands on.
local left, home = 0, nil

-- share: less than 1 when several targets are hit at once.
local function begin(tile, share)
    home = tile
    left = max(6, floor(RB.limits().hit * RB.load * share))
end

---------------------------------------------------------------- mist

-- size: width at its largest, in pixels at zoom 1. thick: 0-1. (vx, vy): drift, it soon slows down.
local function puff(x, y, z, vx, vy, size, thick, delay)
    local amount = RB.mist()
    if amount <= 0 or left <= 0 then return end
    local p = Drops.particle("puff")
    if not p then return end
    left = left - 1
    -- it does not drift through walls
    local v = sqrt(vx * vx + vy * vy)
    local way = v / 3.2
    if v > 0.05 then way = max(0, Path.free(home, x, y, z, vx / v, vy / v, way + 0.1) - 0.1) / (v / 3.2) end
    p.x, p.y, p.z, p.vx, p.vy = x, y, z, vx * min(1, way), vy * min(1, way)
    p.size = size * RB.rnd(0.88, 1.15) * (0.75 + 0.25 * min(1.6, amount)) * 128 / 108
    p.thick, p.born, p.life = min(1, thick * (0.4 + 0.6 * amount)), RB.now + (delay or 0), RB.rnd(0.78, 1)
    p.look, p.angle, p.flip, p.turn = Shapes.pick(Shapes.sheets.mist), RB.rnd(-PI, PI), RB.chance(0.5) and 1 or -1, RB.bell() * 0.25
    p.home = home
end

---------------------------------------------------------------- threads

-- (wx, wy, wz): direction it shoots in, in the world (tiles and levels). length: in heads.
local function thread(x, y, z, wx, wy, wz, length, long, delay)
    if left <= 0 then return end
    local p = Drops.particle("thread")
    if not p then return end
    left = left - 1
    local sx, sy = (wx - wy) * 64, (wx + wy) * 32 - wz * 192
    local s = long and Shapes.sheets.long or Shapes.sheets.thread
    -- a string that comes towards the camera or goes away from it looks shorter
    local seen = min(1, sqrt(sx * sx + sy * sy) / 85)
    p.x, p.y, p.z, p.angle, p.length, p.long, p.sheet = x, y, z, atan2(sy, sx), length * HEAD * (0.72 + 0.28 * seen), long, s
    p.look, p.flip, p.wide, p.dark = Shapes.pick(s), RB.chance(0.5) and 1 or -1, RB.rnd(0.9, 1.25), RB.rnd(0.8, 1.15)
    p.born, p.life, p.push = RB.now + (delay or 0) + RB.rnd(0, 0.03), RB.rnd(0.54, 0.62), RB.rnd(2, 6)
    p.home = home
end

-- n threads around a direction: side and up are the half angles of the fan. Of these, longs are long ones.
local function fan(x, y, z, dx, dy, up, n, side, high, short0, short1, longs, reach)
    local base = atan2(dy, dx)
    longs = whole(longs * min(1.5, RB.threads()))
    n = min(whole(n * RB.threads()), RB.limits().threads - longs)
    for i = 1, n + longs do
        local long = i > n
        -- spread evenly with some disorder, or they would bunch up
        local k = long and RB.rnd(-0.9, 0.9) or ((i - 0.5) / n * 2 - 1 + RB.bell() * 0.35)
        local a = base + k * side
        local e = up + RB.rnd(-1, 1) * high
        local f = cos(e)
        local length = long and RB.rnd(1.55, 2.05) or RB.rnd(short0, short1)
        thread(x + cos(a) * reach, y + sin(a) * reach, z + sin(e) * 0.02, cos(a) * f, sin(a) * f, sin(e) * 0.41, length, long)
    end
end

---------------------------------------------------------------- drops

-- n: how many. spread: half angle. v0, v1: speed in tiles a second. up0, up1: speed upwards in levels a second.
-- marks: how many of them leave a mark of their own where they land.
local function throw(x, y, z, dx, dy, n, spread, v0, v1, up0, up1, size0, size1, marks, role)
    local base = atan2(dy, dx)
    local force = RB.force()
    n = min(whole(n), left)
    for i = 1, n do
        local a = base + RB.bell() * spread * 1.6
        local v = RB.rnd(v0, v1) * force
        local p = Drops.add(x, y, z + RB.rnd(-0.03, 0.03), cos(a) * v, sin(a) * v, RB.rnd(up0, up1), RB.rnd(size0, size1), 0.03,
            role or (i <= marks and "mark" or "show"), home)
        if not p then return end
        left = left - 1
    end
end

---------------------------------------------------------------- marks of the whole hit

local probe = Path.newEnd()

-- size: about 0.5 to 1.3. spread: how wide the blood goes. n: large marks wanted.
local function leaveMarks(x, y, z, dx, dy, size, spread, n, chr)
    n = min(n, RB.limits().patches)
    local base = atan2(dy, dx)
    local amount = min(1.4, sqrt(RB.amount()))
    local reach = 3.2 * min(1.3, RB.force())
    for i = 1, n do
        local a = base + (n > 1 and ((i - 0.5) / n * 2 - 1) * spread or 0) + RB.bell() * 0.15
        local ax, ay = cos(a), sin(a)
        local v = 6.5
        Path.trace(probe, home, x, y, z, ax * v, ay * v, 0.12, nil, true)
        local way = 9
        if probe.what == "face" or probe.what == "back" then way = probe.t * v end
        local walls = RB.wallsEnabled() and probe.what == "face" and RB.chance(RB.wallAmount())
        if walls and way < 0.5 then
            Faces.close(probe, RB.rnd(0.36, 0.46) * size * amount, i == 1 and chr or nil, RB.now + 0.12)
        elseif walls and way < reach then
            -- a splash is seen a moment after the shot, also when the wall is near
            Faces.splash(probe, RB.rnd(0.42, 0.58) * size * amount, RB.now + RB.rnd(0.3, 0.39))
        end
        -- What does not reach the wall falls to the floor on the way.
        local length = min(RB.rnd(1.15, 1.75) * (0.6 + 0.4 * size) * min(1.3, RB.force()), way)
        if length > 0.35 then
            local from = 0.12 + i * 0.05
            Drops.burst(home, x + ax * from, y + ay * from, ax, ay, max(0.7, length), RB.rnd(0.8, 1.1) * min(1.5, 0.8 + spread * 0.5) * amount,
                RB.now + RB.rnd(0.34, 0.46))
        end
    end
end

---------------------------------------------------------------- one hit

-- A blow or shot through the point (x, y, z). (dx, dy): the way the blood goes. up0, up1: its upward speed.
-- o: chr, tile (where chr stands), share, zone, power, lying, near (0-1, how much of the shot hit), side (which way a blade swept).
function Effects.hit(kind, x, y, z, dx, dy, up0, up1, o)
    begin(o.tile, o.share or 1)
    local amount = RB.amount()
    local head = o.zone == "head"
    local power = o.power
    local force = 0.85 + 0.15 * RB.force()
    -- the far side of the body
    local ox, oy = x + dx * 0.13, y + dy * 0.13
    local tilt = o.lying and 0.5 or 0.12
    local wide = o.lying and 1.6 or 1
    if kind == "bullet" then
        local size = (head and 2.6 or 1.9) * HEAD * force
        puff(ox + dx * 0.10, oy + dy * 0.10, z, dx * 0.9, dy * 0.9, size, head and 0.95 or 0.8)
        if head then fan(ox, oy, z, dx, dy, tilt, RB.rnd(8, 13), 1.25, 1.0, 0.75, 1.15, RB.rnd(1, 2), 0.02)
        else fan(ox, oy, z, dx, dy, tilt, RB.rnd(2, 5), 0.8, 0.7, 0.5, 0.8, 0, 0.02) end
        leaveMarks(x, y, z, dx, dy, head and 1 or 0.8, 0.1 * wide, 1, o.chr)
        throw(ox, oy, z, dx, dy, (head and 9 or 6) * amount, 0.3 * wide, 1.2, 4.2, up0, up1, 0.55, 1.2, 2)
    elseif kind == "shotgun" then
        -- All pellets together: the more of them hit, the stronger and wider.
        local near = o.near
        local size = (2.2 + 2.6 * near) * HEAD * force
        puff(ox + dx * 0.12, oy + dy * 0.12, z, dx * 1.1, dy * 1.1, size, 0.95)
        if near > 0.4 then
            puff(ox + dx * 0.3 + RB.bell() * 0.12, oy + dy * 0.3 + RB.bell() * 0.12, z - 0.05, dx * 1.6, dy * 1.6, size * 0.7, 0.8, 0.03)
        end
        fan(ox, oy, z, dx, dy, tilt, 5 + 8 * near, 1.5, 1.1, 0.7, 1.15, 0.6 + 1.2 * near, 0.09)
        leaveMarks(x, y, z, dx, dy, 0.85 + 0.45 * near, 0.45 * wide, near > 0.4 and 3 or 1, o.chr)
        if near > 0.4 then throw(ox, oy, z, dx, dy, 1, 0.9, 0.8, 2.6, 0.2, 0.9, 0.7, 1.2, 0, "flesh") end
        throw(ox, oy, z, dx, dy, (6 + 10 * near) * amount, 0.65 * wide, 1.2, 5, up0, up1, 0.6, 1.4, 2)
    elseif kind == "slash" or kind == "chop" then
        -- The blood follows the edge: it leaves one after another along the arc of the swing.
        local base, side = atan2(dy, dx), o.side
        puff(ox, oy, z, dx * 0.5, dy * 0.5, 1.25 * HEAD * force, 0.42)
        local n = min(whole((head and 7 or 4.5) * power * RB.threads()), RB.limits().threads)
        for i = 1, n do
            local k = (i - 0.5) / n * 2 - 1
            local a = base + side * k * 1.05
            local e = RB.rnd(-0.15, 0.55) + tilt
            -- along the cut, across the way of the blood
            thread(x - dy * side * k * 0.14 + dx * 0.08, y + dx * side * k * 0.14 + dy * 0.08, z - k * 0.03, cos(a) * cos(e), sin(a) * cos(e), sin(e) * 0.41,
                RB.rnd(0.75, 1.15), false, (k + 1) * 0.045)
        end
        leaveMarks(x, y, z, dx, dy, 0.55 + 0.15 * power, 0.7, 1, o.chr)
        local drops = min(whole(9 * power * amount), left)
        for i = 1, drops do
            local k = (i - 0.5) / drops * 2 - 1
            local a = base + side * k * 0.95 + RB.bell() * 0.12
            throw(ox, oy, z, cos(a), sin(a), 1, 0, 1.2 + 0.8 * power, 2 + 1.6 * power, up0, up1 * 0.75, 0.6, 1.25, i % 3 == 1 and 1 or 0)
        end
    elseif kind == "stab" then
        -- Little flies: most of the blood runs out of the hole. Some follows the blade out.
        fan(x - dx * 0.13, y - dy * 0.13, z, -dx, -dy, tilt, RB.rnd(2, 3.4), 0.5, 0.5, 0.5, 0.85, 0, 0.02)
        throw(x - dx * 0.13, y - dy * 0.13, z, -dx, -dy, 4 * amount, 0.5, 0.5, 1.7, 0, 0.5, 0.6, 1.05, 3)
    elseif kind == "blast" then
        for i = 1, 3 do
            local a = i / 3 * PI * 2 + RB.bell() * 0.6
            puff(x + cos(a) * 0.14, y + sin(a) * 0.14, z + RB.bell() * 0.12, cos(a) * 1.3, sin(a) * 1.3, RB.rnd(2.6, 3.8) * HEAD, 0.85, RB.rnd(0, 0.05))
        end
        fan(x, y, z, dx, dy, 0.3, 14, PI, 1.1, 0.7, 1.15, 2, 0.14)
        leaveMarks(x, y, z, dx, dy, 1.1, 2.2, 3, nil)
        throw(x, y, z, dx, dy, 3, PI, 0.8, 2.6, 0.2, 0.9, 0.7, 1.2, 0, "flesh")
        throw(x, y, z, dx, dy, 18 * amount, PI, 1.2, 5, 0, 0.8, 0.6, 1.4, 3)
    else   -- blunt
        if head then puff(ox, oy, z, dx * 0.4, dy * 0.4, 0.95 * HEAD, 0.32 * min(1.3, power)) end
        fan(ox, oy, z, dx, dy, tilt, (head and 3 or 1.5) * power, 0.8, 0.6, 0.35, 0.6, 0, 0.02)
        throw(ox, oy, z, dx, dy, 4.5 * power * amount, 0.45 * wide, 0.8, 1.4 + 1.3 * power, up0, up1 * 0.6, 0.5, 0.95, 3)
    end
end

-- A skull that breaks.
function Effects.crush(tile, x, y, z, dx, dy, lying)
    begin(tile, 1)
    local amount = RB.amount()
    puff(x, y, z, dx * 0.6, dy * 0.6, 2.4 * HEAD, 0.75)
    fan(x, y, z, dx, dy, lying and 0.7 or 0.2, 9, lying and PI or 1.4, 0.9, 0.7, 1.1, 1.5, 0.05)
    if lying then Drops.splash(x, y, floor(z), dx, dy, RB.rnd(0.55, 0.75))
    else leaveMarks(x, y, z, dx, dy, 0.9, 0.3, 1, nil) end
    throw(x, y, z, dx, dy, 3, 0.9, 0.8, 2.6, 0.2, 0.9, 0.7, 1.2, 0, "flesh")
    throw(x, y, z, dx, dy, 10 * amount, lying and PI or 0.7, 0.8, 3.4, 0.1, 0.8, 0.6, 1.4, lying and 4 or 2)
end

-- Run over by a car.
function Effects.run(tile, x, y, z, dx, dy)
    begin(tile, 1)
    puff(x + dx * 0.2, y + dy * 0.2, z, dx, dy, 3 * HEAD, 0.7)
    fan(x, y, z, dx, dy, 0.2, 7, 1.2, 0.8, 0.7, 1.1, 1, 0.1)
    leaveMarks(x, y, z, dx, dy, 1.2, 0.35, 2, nil)
    throw(x, y, z, dx, dy, 10 * RB.amount(), 0.7, 1.5, 5, 0, 0.8, 0.6, 1.4, 2)
end
