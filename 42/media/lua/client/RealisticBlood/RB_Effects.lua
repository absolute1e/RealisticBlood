-- What flies out of a wound. Three layers:
--   1. mist: a soft see-through cloud behind the target that grows, tears from its edges and is gone within a second;
--   2. threads: thin dark strings that shoot out like twigs, stretch, tear into bits and fall;
--   3. the blood that really flies (RB_Particles): it leaves splashes, dots and drops where it lands.
require "RealisticBlood/RB_Particles"

local RB = RealisticBlood
local Shapes = RB.Shapes
local Effects = {}
RB.Effects = Effects

local floor, sin, cos, atan2, sqrt, min, max = math.floor, math.sin, math.cos, math.atan2, math.sqrt, math.min, math.max
local PI = math.pi

local HEAD = 20   -- height of a head on the screen in pixels, at zoom 1

local puffs = {}
local threads = {}

Effects.puffs = function() return puffs end
Effects.threads = function() return threads end

local function whole(n) return floor(n + RB.rnd(0, 1)) end

---------------------------------------------------------------- mist

-- size: width at its largest, in pixels at zoom 1. thick: 0-1. (vx, vy, vz): drift, it soon slows down.
local function puff(x, y, z, vx, vy, vz, size, thick, delay)
    local amount = RB.mist()
    if amount <= 0 or #puffs >= RB.limits().puffs then return end
    puffs[#puffs + 1] = {
        x = x, y = y, z = z, vx = vx, vy = vy, vz = vz, size = size * RB.rnd(0.88, 1.15) * (0.75 + 0.25 * min(1.6, amount)) * 128 / 108,
        thick = min(1, thick * (0.4 + 0.6 * amount)), born = RB.now + (delay or 0), life = RB.rnd(0.78, 1),
        look = Shapes.pick(Shapes.sheets.mist), angle = RB.rnd(-PI, PI), flip = RB.chance(0.5) and 1 or -1, turn = RB.bell() * 0.25,
        tile = RB.tile(floor(x), floor(y), floor(z + 0.001)),
    }
end

---------------------------------------------------------------- threads

-- (wx, wy, wz): direction it shoots in, in the world (tiles and levels). length: in heads.
local function thread(x, y, z, wx, wy, wz, length, long, delay)
    if #threads >= RB.limits().threads then return end
    local sx, sy = (wx - wy) * 64, (wx + wy) * 32 - wz * 192
    local s = long and Shapes.sheets.long or Shapes.sheets.thread
    -- a string that comes towards the camera or goes away from it looks shorter
    local seen = min(1, sqrt(sx * sx + sy * sy) / 85)
    threads[#threads + 1] = {
        x = x, y = y, z = z, angle = atan2(sy, sx), length = length * HEAD * (0.72 + 0.28 * seen), long = long, sheet = s,
        look = Shapes.pick(s), flip = RB.chance(0.5) and 1 or -1, wide = RB.rnd(0.9, 1.25), dark = RB.rnd(0.8, 1.15),
        born = RB.now + (delay or 0) + RB.rnd(0, 0.03), life = RB.rnd(0.54, 0.62), push = RB.rnd(2, 6), tile = RB.tile(floor(x), floor(y), floor(z + 0.001)),
    }
end

-- n threads around a direction: side and up are the half angles of the fan.
local function fan(x, y, z, dx, dy, up, n, side, high, short0, short1, longs, reach)
    local base = atan2(dy, dx)
    n = whole(n * RB.threads())
    longs = whole(longs * min(1.5, RB.threads()))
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

---------------------------------------------------------------- flying blood

-- n: how many. spread: half angle. v0, v1: speed in tiles a second. up0, up1: speed upwards in levels a second.
local function throw(x, y, z, dx, dy, n, spread, v0, v1, up0, up1, size0, size1, role, volume)
    local base = atan2(dy, dx)
    local force = RB.force()
    for _ = 1, whole(n) do
        local a = base + RB.bell() * spread * 1.6
        local v = RB.rnd(v0, v1) * force
        RB.Drops.add(x + cos(a) * 0.05, y + sin(a) * 0.05, z + RB.rnd(-0.03, 0.03), cos(a) * v, sin(a) * v, RB.rnd(up0, up1),
            RB.rnd(size0, size1), volume or 0.02, role)
    end
end

function Effects.flesh(x, y, z, dx, dy, n)
    throw(x, y, z, dx, dy, n * RB.amount(), 0.9, 0.8, 2.6, 0.2, 0.9, 0.7, 1.2, "flesh")
end

---------------------------------------------------------------- one hit

-- A blow or shot through the point (x, y, z). (dx, dy): the way the blood goes. up0, up1: its upward speed.
-- o: zone, power, lying, near (0-1, how close a shotgun was), side (which way a blade swept).
function Effects.hit(kind, x, y, z, dx, dy, up0, up1, o)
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
        puff(ox + dx * 0.10, oy + dy * 0.10, z, dx * 0.9, dy * 0.9, 0.02, size, head and 0.95 or 0.8)
        if head then
            fan(ox, oy, z, dx, dy, tilt, RB.rnd(8, 14), 1.25, 1.0, 0.75, 1.15, RB.rnd(1, 2), 0.02)
        else
            fan(ox, oy, z, dx, dy, tilt, RB.rnd(2, 5), 0.8, 0.7, 0.5, 0.8, 0, 0.02)
        end
        throw(ox, oy, z, dx, dy, 1, 0.06 * wide, 5, 6, 0, 0.2, head and 1 or 0.8, head and 1.1 or 0.9, "splash")
        throw(ox, oy, z, dx, dy, (head and 3 or 2) * amount, 0.2 * wide, 1.6, 5, up0, up1 * 0.6, 0.75, 1, "speck")
        throw(ox, oy, z, dx, dy, (head and 7 or 4) * amount, 0.3 * wide, 1.2, 4.2, up0, up1, 0.55, 1.2)
    elseif kind == "shotgun" then
        local near = o.near
        local size = (2.2 + 2.6 * near) * HEAD * force
        puff(ox + dx * 0.12, oy + dy * 0.12, z, dx * 1.1, dy * 1.1, 0.02, size, 0.95)
        if near > 0.4 then
            puff(ox + dx * 0.3 + RB.bell() * 0.12, oy + dy * 0.3 + RB.bell() * 0.12, z - 0.05, dx * 1.6, dy * 1.6, 0, size * 0.7, 0.8, 0.03)
            puff(x - dx * 0.1, y - dy * 0.1, z, -dx * 0.4, -dy * 0.4, 0, size * 0.45, 0.6, 0.02)
        end
        fan(ox, oy, z, dx, dy, tilt, 6 + 8 * near, 1.5, 1.1, 0.7, 1.15, 0.6 + 1.2 * near, 0.09)
        throw(ox, oy, z, dx, dy, 1 + near, 0.26 * wide, 4.5, 6, 0, 0.2, 0.95, 1.15, "splash")
        throw(ox, oy, z, dx, dy, (2 + 3 * near) * amount, 0.55 * wide, 1.4, 5, up0, up1 * 0.7, 0.8, 1.2, "speck")
        throw(ox, oy, z, dx, dy, (5 + 7 * near) * amount, 0.65 * wide, 1.2, 5, up0, up1, 0.6, 1.4)
        if near > 0.4 then Effects.flesh(ox, oy, z, dx, dy, 2) end
    elseif kind == "slash" or kind == "chop" then
        -- The blood follows the edge: it leaves one after another along the arc of the swing.
        local base, side = atan2(dy, dx), o.side
        puff(ox, oy, z, dx * 0.5, dy * 0.5, 0, 1.25 * HEAD * force, 0.42)
        local n = whole((head and 7 or 4.5) * power * RB.threads())
        for i = 1, n do
            local k = (i - 0.5) / n * 2 - 1
            local a = base + side * k * 1.05
            local e = RB.rnd(-0.15, 0.55) + tilt
            -- along the cut, across the way of the blood
            thread(x - dy * side * k * 0.14 + dx * 0.08, y + dx * side * k * 0.14 + dy * 0.08, z - k * 0.03, cos(a) * cos(e), sin(a) * cos(e), sin(e) * 0.41,
                RB.rnd(0.75, 1.15), false, (k + 1) * 0.045)
        end
        if head and RB.chance(0.5 * min(1.5, RB.threads())) then thread(ox, oy, z, dx, dy, 0.15, RB.rnd(1.5, 1.8), true, 0.05) end
        local drops = whole(9 * power * amount)
        for i = 1, drops do
            local k = (i - 0.5) / drops * 2 - 1
            local a = base + side * k * 0.95 + RB.bell() * 0.12
            throw(ox, oy, z, cos(a), sin(a), 1, 0, 1.2 + 0.8 * power, 2 + 1.6 * power, up0, up1 * 0.75, 0.6, 1.25)
        end
        throw(ox, oy, z, dx, dy, 1.6 * power * amount, 0.5, 1.4, 2.6, 0, 0.4, 0.6, 0.85, "speck")
    elseif kind == "stab" then
        -- Little flies: most of the blood runs out of the hole. Some follows the blade out.
        fan(x - dx * 0.13, y - dy * 0.13, z, -dx, -dy, tilt, RB.rnd(2, 3.4), 0.5, 0.5, 0.5, 0.85, 0, 0.02)
        throw(x - dx * 0.13, y - dy * 0.13, z, -dx, -dy, 4 * amount, 0.5, 0.5, 1.7, 0, 0.5, 0.6, 1.05)
    elseif kind == "blast" then
        for i = 1, 5 do
            local a = i / 5 * PI * 2 + RB.bell() * 0.6
            puff(x + cos(a) * 0.14, y + sin(a) * 0.14, z + RB.bell() * 0.12, cos(a) * 1.3, sin(a) * 1.3, 0.05, RB.rnd(2.6, 3.8) * HEAD, 0.85, RB.rnd(0, 0.05))
        end
        fan(x, y, z, dx, dy, 0.3, 16, PI, 1.1, 0.7, 1.15, 3, 0.14)
        for i = 1, 3 do
            local a = i / 3 * PI * 2 + RB.bell()
            throw(x, y, z, cos(a), sin(a), 1, 0.2, 3, 5, 0, 0.4, 0.9, 1.1, "splash")
        end
        throw(x, y, z, dx, dy, 9 * amount, PI, 1.4, 4, 0, 0.6, 0.8, 1.2, "speck")
        throw(x, y, z, dx, dy, 18 * amount, PI, 1.2, 5, 0, 0.8, 0.6, 1.4)
        Effects.flesh(x, y, z, dx, dy, 3)
        Effects.flesh(x, y, z, -dx, -dy, 3)
    else   -- blunt
        if head then puff(ox, oy, z, dx * 0.4, dy * 0.4, 0, 0.95 * HEAD, 0.32 * min(1.3, power)) end
        fan(ox, oy, z, dx, dy, tilt, (head and 3 or 1.5) * power, 0.8, 0.6, 0.35, 0.6, 0, 0.02)
        throw(ox, oy, z, dx, dy, 4.5 * power * amount, 0.45 * wide, 0.8, 1.4 + 1.3 * power, up0, up1 * 0.6, 0.5, 0.95)
        throw(ox, oy, z, dx, dy, 0.6 * power * amount, 0.3, 1, 2, 0, 0.3, 0.5, 0.7, "speck")
    end
end

-- A skull that breaks.
function Effects.crush(x, y, z, dx, dy, lying)
    local amount = RB.amount()
    puff(x, y, z, dx * 0.6, dy * 0.6, 0.03, 2.4 * HEAD, 0.75)
    fan(x, y, z, dx, dy, lying and 0.7 or 0.2, 9, lying and PI or 1.4, 0.9, 0.7, 1.1, 1.5, 0.05)
    if lying then RB.Drops.splash(x, y, floor(z), dx, dy, RB.rnd(0.55, 0.75)) end
    throw(x, y, z, dx, dy, 5 * amount, lying and PI or 0.6, 1, 2.6, 0, 0.5, 0.8, 1.1, "speck")
    throw(x, y, z, dx, dy, 10 * amount, lying and PI or 0.7, 0.8, 3.4, 0.1, 0.8, 0.6, 1.4)
    if not lying then throw(x, y, z, dx, dy, 1, 0.1, 4, 5, 0, 0.2, 0.9, 1.1, "splash") end
    Effects.flesh(x, y, z, dx, dy, 6)
end

-- Run over by a car.
function Effects.run(x, y, z, dx, dy)
    local amount = RB.amount()
    puff(x + dx * 0.2, y + dy * 0.2, z, dx, dy, 0, 3 * HEAD, 0.7)
    fan(x, y, z, dx, dy, 0.2, 7, 1.2, 0.8, 0.7, 1.1, 1, 0.1)
    throw(x, y, z, dx, dy, 1, 0.2, 3.5, 5, 0, 0.2, 0.9, 1.1, "splash")
    throw(x, y, z, dx, dy, 5 * amount, 0.6, 1.5, 4, 0, 0.5, 0.8, 1.1, "speck")
    throw(x, y, z, dx, dy, 10 * amount, 0.7, 1.5, 5, 0, 0.8, 0.6, 1.4)
end

---------------------------------------------------------------- update

local function filter(list)
    local n, count = 0, #list
    for i = 1, count do
        local e = list[i]
        if RB.now - e.born < e.life then
            n = n + 1
            list[n] = e
        end
    end
    for i = count, n + 1, -1 do list[i] = nil end
end

function Effects.update(dt)
    for i = 1, #puffs do
        local p = puffs[i]
        if RB.now >= p.born then
            local drag = max(0, 1 - 3.2 * dt)
            p.vx, p.vy, p.vz = p.vx * drag, p.vy * drag, p.vz * drag - 0.04 * dt
            local x, y = p.x + p.vx * dt, p.y + p.vy * dt
            local tx, ty = floor(x), floor(y)
            local tile = p.tile
            if tx ~= tile.x or ty ~= tile.y then
                -- mist does not go through walls
                local other = RB.tile(tx, ty, tile.z)
                if tx ~= tile.x and ty ~= tile.y or RB.blocked(tile, other) then
                    x, y, p.vx, p.vy = p.x, p.y, 0, 0
                else
                    p.tile = other
                end
            end
            p.x, p.y, p.z = x, y, p.z + p.vz * dt
        end
    end
    if #puffs > 0 then filter(puffs) end
    if #threads > 0 then filter(threads) end
end

function Effects.reset() puffs, threads = {}, {} end
