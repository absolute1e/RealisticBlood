-- What flies out of a wound. All of it starts in the wound and goes the same way:
--   1. mist: a soft see-through cloud that is blown out of the wound, slows down, tears from its edges and is gone within a second;
--   2. threads: thin dark strings that shoot out like twigs, fly on, bend down in an arc and tear into bits;
--   3. drops, and the marks the blood leaves where and when it comes down: on the floor behind the target and on a wall.
-- One shot at one target is one effect, however many pellets it had and whichever of them was the deadly one.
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
local probe = Path.newEnd()

-- No two hits look alike: each has a character of its own, which is found once when it happens. Every number here is 1 on average, so over
-- many hits there is as much blood as without it.
local own = {}
-- How much a part of the body bleeds. Weighed by how often each is hit (head 6, chest 2, belly, arms 1, legs 0.5) this is 1 as well.
local PART = { head = 1.02, neck = 1.02, chest = 1.08, belly = 1.05, arm = 0.8, legs = 0.8 }
local PART_WIDE = { head = 0.95, belly = 1.1, legs = 1.1 }

local function character(o)
    local part = o and o.at and o.at.part
    local much = PART[part] or 1
    -- from close by a little more than from afar; a shotgun has its pellets for that
    if o and o.distance and o.kind ~= "shotgun" then much = much * max(0.9, min(1.07, 1.07 - 0.02 * o.distance)) end
    own.marks, own.thick, own.thin = much * RB.rnd(0.78, 1.22), RB.rnd(0.72, 1.28), RB.rnd(0.72, 1.28)      -- marks on the floor: all, heavy, light
    own.drops, own.strings, own.long = much * RB.rnd(0.7, 1.3), much * RB.rnd(0.7, 1.3), RB.rnd(0.82, 1.18)  -- in the air
    own.wide = RB.rnd(0.65, 1.35) * (PART_WIDE[part] or 1)
    own.reach, own.size = RB.rnd(0.8, 1.2) * (part == "legs" and 0.9 or 1), RB.rnd(0.86, 1.14)
    own.lean = RB.bell() * 0.2                 -- the whole of it goes a little to one side
    own.heap = RB.rnd(0.68, 1.4)               -- less than 1: thicker far away, more: thicker near the body
    own.jet = RB.chance(0.45) and (RB.chance(0.5) and 1 or -1) * RB.rnd(0.22, 0.5) or nil      -- a third of it goes its own way
end

-- share: less than 1 when several targets are hit at once. o: see Effects.hit, or nil.
local function begin(tile, share, o)
    home = tile
    character(o)
    left = max(10, floor(RB.limits().hit * share * max(1, own.drops)))
end

---------------------------------------------------------------- mist

-- size: width at its largest, in pixels at zoom 1. thick: 0-1. (vx, vy): drift, it soon slows down.
local function puff(x, y, z, vx, vy, size, thick, delay)
    local amount = RB.mist() * RB.load
    if amount <= 0 or left <= 0 then return end
    local p = Drops.particle("puff")
    if not p then return end
    left = left - 1
    -- it does not drift through walls
    local v = sqrt(vx * vx + vy * vy)
    local way = 1
    if v > 0.05 then way = max(0, Path.free(home, x, y, z, vx / v, vy / v, v / 3.2 + 0.15) - 0.15) / (v / 3.2) end
    p.x, p.y, p.z, p.vx, p.vy = x, y, z, vx * min(1, way), vy * min(1, way)
    p.size = size * RB.rnd(0.88, 1.15) * (0.75 + 0.25 * min(1.6, amount)) * 128 / 108
    p.thick, p.born, p.life = min(1, thick * (0.4 + 0.6 * amount)), RB.now + (delay or 0), RB.rnd(0.78, 1)
    p.look, p.angle, p.flip, p.turn = Shapes.pick(Shapes.sheets.mist), RB.rnd(-PI, PI), RB.chance(0.5) and 1 or -1, RB.bell() * 0.25
    p.home = home
end

---------------------------------------------------------------- threads

-- (wx, wy, wz): direction it shoots in, in the world (tiles and levels). length: in heads.
-- Threads and drops of a wound at the floor stay low.
local low = false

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
    p.born, p.life, p.push = RB.now + (delay or 0) + RB.rnd(0, 0.03), RB.rnd(0.54, 0.62), (long and RB.rnd(44, 62) or RB.rnd(26, 56)) * (0.4 + 0.6 * RB.force()) * (0.45 + 0.55 * seen)
    p.home, p.low, p.turned, p.turnedAt = home, low, 0, 0
end

-- n short splashes around a direction, and longs strings: few, or they look like a tuft of hair. side and up are the half angles of the fan.
-- times: of the usual limit.
local function fan(x, y, z, dx, dy, up, n, side, high, short0, short1, longs, reach, times)
    local base = atan2(dy, dx) + own.lean
    side = side * (0.5 + 0.5 * own.wide)
    longs = whole(longs * min(1.5, RB.threads()))
    n = whole(min(n * RB.threads(), RB.limits().threads * (times or 1) - longs) * own.strings)
    for i = 1, n + longs do
        local long = i > n
        -- spread evenly with some disorder, or they would bunch up
        local k = long and ((i - n - 0.5) / longs * 2 - 1) * 0.8 + RB.bell() * 0.4 or ((i - 0.5) / n * 2 - 1 + RB.bell() * 0.35)
        local a = base + k * side
        local e = up + RB.rnd(-1, 1) * high
        local f = cos(e)
        local length = (long and RB.rnd(1.55, 2.05) or RB.rnd(short0, short1)) * own.long
        thread(x + cos(a) * reach, y + sin(a) * reach, z + sin(e) * 0.02, cos(a) * f, sin(a) * f, sin(e) * 0.41, length, long)
    end
end

---------------------------------------------------------------- drops

-- n: how many. spread: half angle. v0, v1: speed in tiles a second. up0, up1: speed upwards in levels a second.
-- marks: how many of them leave a mark of their own where they land.
local function throw(x, y, z, dx, dy, n, spread, v0, v1, up0, up1, size0, size1, marks, role)
    local base = atan2(dy, dx) + own.lean
    local force = RB.force() * (0.6 + 0.4 * own.reach)
    -- single drops along the arc of a blade are counted before
    if n > 1 then n, marks = n * own.drops, whole(marks * own.drops) end
    spread, size0, size1 = spread * own.wide, size0 * own.size, size1 * own.size
    -- Fewer drops are shown while the frame rate is low, but those that leave marks all fly.
    n = max(min(marks, n), n * RB.load)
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

---------------------------------------------------------------- blows with something blunt

-- A blow leaves lines, long drops with a tail that point the way it went, and small drops around them, most of them by the feet.
-- Every blow goes its own way, never the same twice running. cone: half angle of the lines, lines and much: how many lines and drops there are of
-- the usual, wide: half angle of the drops, reach: how far they get, near: how many stay by the feet.
local BLOWS = {
    { cone = 0.25, lines = 1, much = 0.9, wide = 0.35, reach = 1.1, near = 0.55 },          -- narrow
    { cone = 0.62, lines = 1.15, much = 1.1, wide = 1.1, reach = 0.9, near = 0.6 },        -- wide
    { cone = 0.32, lines = 1, much = 1, wide = 0.6, reach = 1, near = 0.6, aside = true }, -- a little to one side
    { cone = 0.42, lines = 0.9, much = 1.2, wide = 2.2, reach = 0.6, near = 0.85 },        -- the drops all around the feet
}
local HARDLY = { cone = 0.25, lines = 0.4, much = 0.35, wide = 0.7, reach = 0.8, near = 0.7 }     -- hardly any: only a first blow, and seldom
local lastBlow = 0

local function blow(first)
    if first and RB.chance(0.15) then return HARDLY end
    local k = lastBlow
    while k == lastBlow do k = 1 + ZombRand(#BLOWS) end
    lastBlow = k
    return BLOWS[k]
end

-- Into the air, so that it comes down `far` tiles away. what: see Drops.dab. Returns false if there is no room for it.
local function lob(x, y, z, a, far, rise, what)
    if left <= 0 then return false end
    -- so long it is in the air, and so fast it has to be
    local t = max(0.1, (rise + sqrt(rise * rise + 4 * Path.FALL * max(0.02, z - home.z))) / (2 * Path.FALL))
    local p = Drops.add(x, y, z + RB.rnd(-0.03, 0.03), cos(a) * far / t, sin(a) * far / t, rise, RB.rnd(0.5, 0.95) * own.size, 0.03, "mark", home)
    if not p then return false end
    p.dab = what
    left = left - 1
    return true
end

-- The lines. Each has an angle and a distance of its own, spread evenly with some disorder, and the next one another length: no two lie side by side.
-- strength: 0 for the first blow, 1 for the third and later ones, 2 for the last one to the head. rest: the share that does not go to a wall.
local LINES = { 0.14, 0.20, 0.275 }
local laid = {}

local function lines(x, y, z, dx, dy, strength, style, up0, up1, rest, power)
    local base = atan2(dy, dx) + own.lean * 0.6 + (style.aside and (RB.chance(0.5) and 1 or -1) * RB.rnd(0.2, 0.4) or 0)
    local cone = style.cone * (low and 1.5 or 1) * RB.rnd(0.85, 1.2)
    local n = strength == 0 and RB.rnd(2, 3.4) or strength < 2 and RB.rnd(3, 4) + strength * 0.4 or RB.rnd(3.8, 4.8)
    n = max(1, whole(n * style.lines * rest * power * RB.amount() * min(1.15, max(0.85, own.drops)) - 0.2))
    if rest <= 0.2 then return end
    local start, size = RB.rnd(0, 1), ZombRand(3)
    local force = (0.6 + 0.4 * RB.force()) * (low and 0.7 or 1) * (strength == 0 and 0.8 or 1)
    for i = 1, n do
        local a = base + (n > 1 and ((i - 0.5) / n * 2 - 1) or 0) * cone + RB.bell() * (0.1 + cone * 0.35)
        local far = (0.32 + 0.95 * ((start + i * 0.618) % 1)) * force
        if RB.chance(strength == 0 and 0.02 or 0.07) then far = far + RB.rnd(0.4, 0.8) end
        -- not on top of one of the same blow
        for j = 1, (i - 1) * 2 do
            local k = (j - 1) % (i - 1) + 1
            local b, c = laid[k * 2 - 1], laid[k * 2]
            if (cos(a) * far - b) ^ 2 + (sin(a) * far - c) ^ 2 < 0.045 then far = far + 0.17 end
        end
        laid[i * 2 - 1], laid[i * 2] = cos(a) * far, sin(a) * far
        size = (size + 1 + ZombRand(2)) % 3
        -- short and middle ones at first, long ones at last, all kinds between
        local k = strength == 0 and (size == 2 and RB.chance(0.5) and 2 or 1) or strength == 2 and (size == 0 and 2 or 3) or size == 2 and RB.chance(0.45) and 1 or 1 + size
        local long = LINES[k]
        if Path.free(home, x, y, z, cos(a), sin(a), far + 0.2) >= far + 0.2 and not lob(x, y, z, a, far, RB.rnd(min(up0, up1 * 0.6), max(up0, up1 * 0.6)) * 0.6, strength == 2 and -long or long) then return end
    end
end

-- n drops that come down where they are meant to: most of them by the feet, few further off. They are heavy and fly low. what: see Drops.dab.
local function spatter(x, y, z, dx, dy, n, style, up0, up1, what)
    local base = atan2(dy, dx) + own.lean
    local wide = (low and 1.6 or 1) * style.wide * (0.6 + 0.4 * own.wide)
    local up, force = up1 * 0.6, 0.6 + 0.4 * RB.force()
    for _ = 1, whole(n * style.much * own.drops) do
        local near = RB.chance(style.near)
        local far = (near and RB.rnd(0.08, 0.5) or RB.chance(0.85) and RB.rnd(0.45, 0.95) or RB.rnd(0.95, 1.4)) * style.reach * force * own.reach * (low and 0.7 or 1)
        local a = base + RB.bell() * wide * (near and 2.2 or 1.5)
        -- before a wall it falls down: what gets there was thrown by toWalls
        far = min(far, max(0.03, Path.free(home, x, y, z, cos(a), sin(a), far + 0.12) - 0.12))
        if not lob(x, y, z, a, far, RB.rnd(min(up0, up), max(up0, up)) * 0.7, what) then return end
    end
end

-- What of n drops thrown like this comes to a wall flies there. Returns the share of the others: those are for the floor.
local function toWalls(x, y, z, dx, dy, n, spread, v0, v1, up0, up1, size0, size1)
    if not RB.wallsEnabled() then return 1 end
    local base, force = atan2(dy, dx) + own.lean, RB.force() * (0.6 + 0.4 * own.reach)
    n = whole(max(0, n * own.drops - 0.25))       -- as many as left a mark before: that number was rounded twice
    local there = 0
    for _ = 1, n do
        local a, v, up = base + RB.bell() * spread * own.wide * 1.6, RB.rnd(v0, v1) * force, RB.rnd(up0, up1)
        Path.trace(probe, home, x, y, z, cos(a) * v, sin(a) * v, up, Drops.source)
        if probe.what == "face" then
            there = there + 1
            if left > 0 and Drops.add(x, y, z, cos(a) * v, sin(a) * v, up, RB.rnd(size0, size1) * own.size, 0.03, "mark", home) then left = left - 1 end
        end
    end
    return n > 0 and 1 - there / n or 1
end

---------------------------------------------------------------- marks where the blood comes down

local FAN = 1.36      -- length of one part of the fan on the floor

-- The blood that leaves the wound at (x, y, z) along (dx, dy). It flies in an arc, so it comes down behind the target: the slowest from
-- half a tile on, the fastest up to reach tiles away, thick at the beginning and thinner further out.
-- behind: how far the feet are behind the wound; a body that leans towards the shot must not fall on its blood.
-- thick, thin: how many parts of the fan of each kind. specks: patches of fine dots. spread: half angle. walls: splashes on a wall.
-- The marks are worked out a few at a time in the following frames: they are only seen when the blood is down, half a second later.
local RAYS = 5       -- in one frame
local jobs, spareJobs = {}, {}
local rehearsal = false      -- nothing is laid anywhere

local function comeDown(x, y, z, dx, dy, reach, thick, thin, specks, spread, walls, size, chr, behind)
    -- at the floor it starts right at the wound and lies partly around it
    local ground = low
    local blood = RB.limits().blood * RB.amount()
    local j = spareJobs[#spareJobs] or {}
    spareJobs[#spareJobs] = nil
    j.home, j.x, j.y, j.z, j.base, j.at = home, x, y, z, atan2(dy, dx) + own.lean, RB.now
    j.reach, j.heap, j.jet = reach * (0.35 + 0.65 * RB.force()) * own.reach, own.heap, own.jet
    j.fall = sqrt(max(0.04, z - home.z) / Path.FALL)      -- seconds until it is down
    blood = blood * own.marks
    j.thick, j.thin, j.specks = whole(thick * blood * own.thick), whole(thin * blood * own.thin), whole(specks * blood)
    if j.thick + j.thin + j.specks == 0 then j.thin = 1 end
    j.walls = max(1, whole(walls * blood))
    spread = spread * own.wide
    j.spread, j.size, j.chr, j.behind, j.ground = spread, size, chr, behind or 0, ground
    j.i, j.n = 0, max(j.walls, j.thick + j.thin + j.specks)
    jobs[#jobs + 1] = j
end

local function ray(j)
    j.i = j.i + 1
    local i, thick, thin, walls, size, reach, behind, home = j.i, j.thick, j.thin, j.walls, j.size, j.reach, j.behind, j.home
    local kind = i <= thick and 1 or i <= thick + thin and 2 or i <= thick + thin + j.specks and 3 or 0
    local a = j.base + RB.bell() * j.spread * 1.5
    if j.jet and i % 3 == 0 and not j.ground then a = j.base + j.jet + RB.bell() * j.spread * 0.6 end
    if j.ground and kind == 3 and i % 2 == 0 then a = RB.rnd(-PI, PI) end
    local ax, ay = cos(a), sin(a)
    local v = reach / j.fall
    -- what stands in the way
    Path.trace(probe, home, j.x, j.y, j.z, ax * v, ay * v, 0, nil, true)
    local stopped = probe.what == "face" or probe.what == "back"
    local way = stopped and probe.t * v or 99
    if rehearsal then return end
    if stopped and i <= walls and probe.what == "face" and RB.wallsEnabled() and RB.chance(RB.wallAmount()) then
        -- It is on the wall when it has flown there, not sooner and not later, and every part flies at a speed of its own.
        local own = v * RB.rnd(0.85, 1.35)
        Path.trace(probe, home, j.x, j.y, j.z, ax * own, ay * own, 0, nil, true)
        if probe.what ~= "face" then Path.trace(probe, home, j.x, j.y, j.z, ax * v, ay * v, 0, nil, true) end
        local born = max(RB.now, j.at + probe.t)
        if way < 0.5 then Faces.close(probe, RB.rnd(0.36, 0.46) * size, i == 1, born)
        else Faces.splash(probe, RB.rnd(0.42, 0.58) * size, born) end
        if walls > 1 then Faces.speck(probe, RB.rnd(0.4, 0.6) * size, RB.bell() * 0.35, RB.bell() * 0.14, nil, born + probe.t * RB.rnd(0.05, 0.5)) end
    end
    if kind == 0 then return end
    if j.ground and kind < 3 and RB.chance(0.4) then
        -- two short splashes beside the wound instead of a long one ahead
        for _ = 1, 2 do
            local b = j.base + RB.rnd(-2.6, 2.6)
            local far = RB.rnd(0.22, 0.42)
            if Path.free(home, j.x, j.y, j.z, cos(b), sin(b), far) >= far then Drops.splash(j.x + cos(b) * far, j.y + sin(b) * far, home.z, cos(b), sin(b)) end
        end
        return
    end
    -- how far away the middle of this part comes down
    local from, to
    if kind == 1 then from, to = 0.55 + FAN / 2, max(0.6 + FAN / 2, reach * 0.62)
    elseif kind == 2 then from, to = 0.8 + FAN / 2, max(0.9 + FAN / 2, reach - FAN * 0.35)
    else from, to = 0.5, max(0.7, reach * 0.8) end
    if j.ground then
        if kind == 3 then from, to = 0.12, max(0.3, reach * (i % 2 == 0 and 0.35 or 0.7)) else from, to = FAN / 2 - 0.12, max(FAN / 2, reach - FAN / 2) end
    end
    local at = RB.rnd(0, 1)
    if kind < 3 then at = min(1, ((i - (kind == 2 and thick or 0)) - at) / (kind == 1 and thick or thin)) end
    at = from + (to - from) * max(0, at) ^ j.heap + behind
    if at > way - 0.2 then at = way - RB.rnd(0.2, 0.5) end
    if at <= (j.ground and 0.08 or 0.3) then return end
    local born = max(RB.now, j.at + j.fall * RB.rnd(0.85, 1.12))
    local px, py = j.x + ax * at, j.y + ay * at
    if kind == 3 then Drops.speck(px, py, home.z, ax, ay, born)
    else Drops.fan(kind == 1 and "burst" or "spray", home, px, py, ax, ay, born) end
end

function Effects.update()
    if #jobs == 0 then return end
    -- not in the frame of the shot itself if that has been costly; but a third of the way down it has to go on, however slow the machine is
    local left, least = RAYS, RB.now - jobs[1].at > jobs[1].fall / 3 and 3 or 0
    if not rehearsal and RB.isLate() then left = least end
    while #jobs > 0 and left > 0 do
        local j = jobs[1]
        ray(j)
        left, least = left - 1, least - 1
        if not rehearsal and RB.isLate() then left = min(left, least) end
        if j.i >= j.n then
            j.chr, j.home = nil, nil
            spareJobs[#spareJobs + 1] = j
            table.remove(jobs, 1)
        end
    end
end

-- True while marks of a hit are still being worked out.
function Effects.busy() return #jobs > 0 end

function Effects.reset() jobs, Effects.shown = {}, {} end

---------------------------------------------------------------- one hit

-- For the debug option: where the last hits came from and went to.
Effects.shown = {}

local function remember(x, y, z, dx, dy, reach, at)
    if not RB.debug() then return end
    local list = Effects.shown
    if #list >= 6 then table.remove(list, 1) end
    list[#list + 1] = { x = x, y = y, z = z, dx = dx, dy = dy, reach = reach, floor = home.z, at = RB.now, low = low, name = at and at.part .. ": " .. (at.bone or "by pose") .. ", " .. at.pose or nil }
end

-- A point that is not a hit, with a name.
function Effects.note(x, y, z, name)
    if not RB.debug() then return end
    local list = Effects.shown
    if #list >= 6 then table.remove(list, 1) end
    list[#list + 1] = { x = x, y = y, z = z, at = RB.now, note = true, name = name }
end

-- A blow or shot through the point (x, y, z). (dx, dy): the way the blood goes. up0, up1: its upward speed.
-- o: chr, tile (where chr stands), share, zone, power, lying, near (0-1, how much of the shot hit), near1 and near2 (the same before and after
-- the deadly pellet, or nil), side (which way a blade swept).
function Effects.hit(kind, x, y, z, dx, dy, up0, up1, o)
    begin(o.tile, o.share or 1, o)
    low = o.at ~= nil and o.at.low
    local amount = RB.amount()
    local head = o.zone == "head"
    local power = o.power
    local force = 0.85 + 0.15 * RB.force()
    -- the far side of the body
    local ox, oy = x + dx * 0.08, y + dy * 0.08
    local tilt = low and 0.1 or 0.12
    local wide = low and 2.2 or 1
    local short = low and 0.6 or 1      -- from the floor nothing flies far
    local cloud = low and 0.5 or 1     -- and the mist is small
    local high = low and 0.12 or 1     -- of the fan of threads
    local open = low and 1.7 or 1    -- which opens wider
    local behind = low and 0 or max(0, min(0.8, (o.chr:getX() - x) * dx + (o.chr:getY() - y) * dy))
    if kind == "bullet" then
        local size = (head and 2.6 or 1.9) * HEAD * force * cloud
        local reach = (head and 3 or 2.6) * short
        remember(x, y, z, dx, dy, reach, o.at)
        puff(ox, oy, z, dx * 2.2, dy * 2.2, size, head and 0.95 or 0.8)
        if head then fan(ox, oy, z, dx, dy, tilt, RB.rnd(4, 7), 1.25 * open, 1.0 * high, 0.75, 1.15, RB.rnd(1, 2), 0.02)
        else fan(ox, oy, z, dx, dy, tilt, RB.rnd(2, 4), 0.8 * open, 0.7 * high, 0.5, 0.8, RB.rnd(1, 1.4), 0.02) end
        comeDown(x, y, z, dx, dy, reach, 0, head and 1.4 or 1, 2, 0.12 * wide, 1, head and 1 or 0.85, o.chr, behind)
        throw(ox, oy, z, dx, dy, (head and 13 or 9) * amount, 0.3 * wide, 1.2, 4.2, up0, up1, 0.55, 1.2, 8)
    elseif kind == "shotgun" then
        -- All pellets together: the more of them hit, the stronger and wider.
        local near = o.near
        -- A deadly shot has two parts (Wounds.answer): the amounts of both are added, the size and the reach are those of the whole shot.
        local n1, n2 = o.near1, o.near2
        local function of(a, b) return n1 and 2 * a + b * (n1 + n2) or a + b * near end
        if n1 then left = left * 2 end
        local size = (2.2 + 2.6 * near) * HEAD * force * cloud
        local reach = (2.4 + 1.3 * near) * short
        remember(x, y, z, dx, dy, reach, o.at)
        puff(ox, oy, z, dx * 2.4, dy * 2.4, size, 0.9)
        -- one more cloud a little further on
        if near > 0.4 then puff(ox, oy, max(o.tile.z + 0.03, z - 0.02), dx * 3.8 + RB.bell(), dy * 3.8 + RB.bell(), size * 0.7, 0.62, 0.02) end
        fan(ox, oy, z, dx, dy, tilt, of(2.5, 3), 1.3 * open, 1.0 * high, 0.7, 1.15, 3 + floor(RB.rnd(0, 1 + 2 * near)), 0.03, n1 and 2)
        comeDown(x, y, z, dx, dy, reach, of(0.4, 5.9), of(1.2, 6.8), of(1.5, 3), 0.32 * wide, of(1, 2), 0.9 + 0.35 * near, o.chr, behind)
        local flesh = n1 and (n1 > 0.4 and 3 or 0) + (n2 > 0.4 and 3 or 0) or near > 0.4 and 3 or 0
        if flesh > 0 then throw(ox, oy, z, dx, dy, flesh, 0.9, 0.8, 2.6, 0.2 * high, 0.9 * high, 0.7, 1.2, 0, "flesh") end
        throw(ox, oy, z, dx, dy, of(8, 18) * amount, 0.55 * wide, 1.2, 5, up0, up1, 0.6, 1.4, n1 and 26 or 13)
    elseif kind == "slash" or kind == "chop" then
        -- The blood follows the edge: it leaves one after another along the arc of the swing.
        local base, side = atan2(dy, dx), o.side
        local reach = (1.5 + 0.5 * power) * short
        remember(x, y, z, dx, dy, reach, o.at)
        puff(ox, oy, z, dx * 1.2, dy * 1.2, 1.25 * HEAD * force * cloud, 0.42)
        local n = min(whole((head and 7 or 4.5) * power * RB.threads()), RB.limits().threads)
        for i = 1, n do
            local k = (i - 0.5) / n * 2 - 1
            local a = base + side * k * 1.05
            local e = RB.rnd(-0.15, 0.55) * high + tilt
            -- along the cut, across the way of the blood
            thread(x - dy * side * k * 0.1, y + dx * side * k * 0.1, z - k * 0.03, cos(a) * cos(e), sin(a) * cos(e), sin(e) * 0.41,
                RB.rnd(0.75, 1.15), false, (k + 1) * 0.045)
        end
        comeDown(x, y, z, dx, dy, reach, 0, 0.25 * power, 1.4, 0.7, 1, 0.55 + 0.15 * power, o.chr, behind)
        local drops = min(whole(11 * power * amount * own.drops), left)
        for i = 1, drops do
            local k = (i - 0.5) / drops * 2 - 1
            local a = base + side * k * 0.95 + RB.bell() * 0.12
            throw(ox, oy, z, cos(a), sin(a), 1, 0, 1.2 + 0.8 * power, 2 + 1.6 * power, up0, up1 * 0.75, 0.6, 1.25, 1)
        end
    elseif kind == "stab" then
        -- Little flies: most of the blood runs out of the hole. Some follows the blade out.
        remember(x, y, z, -dx, -dy, 0.8, o.at)
        fan(x - dx * 0.08, y - dy * 0.08, z, -dx, -dy, tilt, RB.rnd(2, 3.4), 0.5 * open, 0.5 * high, 0.5, 0.85, 0, 0.02)
        throw(x - dx * 0.1, y - dy * 0.1, z, -dx, -dy, 5 * amount, 0.5, 0.5, 1.7, 0, 0.5, 0.6, 1.05, 5)
    elseif kind == "blast" then
        remember(x, y, z, dx, dy, 3, o.at)
        for i = 1, 4 do
            local a = i / 4 * PI * 2 + RB.bell() * 0.6
            puff(x + cos(a) * 0.1, y + sin(a) * 0.1, z + RB.bell() * 0.12, cos(a) * 2.4, sin(a) * 2.4, RB.rnd(2.6, 3.8) * HEAD, 0.8, RB.rnd(0, 0.05))
        end
        fan(x, y, z, dx, dy, 0.3, 10, PI, 1.1, 0.7, 1.15, 5, 0.1)
        comeDown(x, y, z, dx, dy, 3, 3, 6, 8, 2.1, 3, 1.1, nil)
        throw(x, y, z, dx, dy, 5, PI, 0.8, 2.6, 0.2, 0.9, 0.7, 1.2, 0, "flesh")
        throw(x, y, z, dx, dy, 20 * amount, PI, 1.2, 5, 0, 0.8, 0.6, 1.4, 20)
    else   -- blunt
        remember(x, y, z, dx, dy, 1.2, o.at)
        if head then puff(ox, oy, z, dx, dy, 0.95 * HEAD * cloud, 0.32 * min(1.3, power)) end
        fan(ox, oy, z, dx, dy, tilt, (head and 3 or 1.5) * power, 0.8 * open, 0.6 * high, 0.35, 0.6, RB.chance(head and 0.6 or 0.35) and 1 or 0, 0.02)
        local rest = toWalls(ox, oy, z, dx, dy, 5.5 * power * amount, 0.45 * wide, 0.8, 1.4 + 1.3 * power, up0, up1 * 0.6, 0.5, 0.95)
        local much, first = o.much or 1, o.before == 0 and not o.last and o.kind == "blunt"      -- not a foot
        local style = blow(first)
        lines(ox, oy, z, dx, dy, o.last and head and 2 or first and 0 or min(1, max(1, o.before or 1) * 0.5), style, up0, up1, rest, power)
        spatter(ox, oy, z, dx, dy, 1.1 * power * amount * much * rest, style, up0, up1, o.last and "last" or first and "few" or "all")
    end
end

-- The whole reckoning of a shot at this place, for nothing: see Render.rehearse. what: any character that stands there.
function Effects.rehearse(what, tile, x, y, z, a)
    if #jobs > 0 then return end
    local shown = Effects.shown
    Effects.shown, rehearsal = {}, true
    Drops.rehearse(function()
        Effects.hit("shotgun", x, y, z, cos(a), sin(a), 0.1, 0.5, { tile = tile, chr = what, zone = "head", power = 1, near = 1 })
        while #jobs > 0 do Effects.update() end
        Drops.update()
    end)
    Effects.shown, rehearsal = shown, false
end

-- A skull that breaks.
-- blunt: by something blunt or a foot, and not by a shot.
function Effects.crush(tile, x, y, z, dx, dy, lying, blunt)
    begin(tile, 1)
    low = lying == true
    local amount = RB.amount()
    puff(x, y, z, dx, dy, (lying and 1.3 or 2.4) * HEAD, 0.75)
    fan(x, y, z, dx, dy, lying and 0.1 or 0.2, 9, lying and PI or 1.4, lying and 0.12 or 0.9, 0.7, 1.1, 1.5, 0.05)
    if lying then
        Drops.splash(x, y, floor(z), dx, dy)
        comeDown(x, y, z, dx, dy, 1, 0, 0, 4, PI, 1, 0.8, nil)
    elseif blunt and Path.free(tile, x, y, z, dx, dy, 2.4) >= 2.4 then
        -- the fan of each is another one: thick and short, wide and thin, off to one side (before a wall it stays as it is)
        local k = RB.rnd(0.35, 1.35)
        local a = atan2(dy, dx) + RB.bell() * 0.5
        comeDown(x, y, z, cos(a), sin(a), 2.2 * RB.rnd(0.55, 1.1), k, 1.7 - k, RB.rnd(2, 4), RB.rnd(0.2, 0.8), 1, RB.rnd(0.75, 1.05), nil)
    else comeDown(x, y, z, dx, dy, 2.2, 1, 1, 4, 0.5, 1, 0.9, nil) end
    throw(x, y, z, dx, dy, 6, 0.9, 0.8, 2.6, lying and 0 or 0.2, lying and 0.2 or 0.9, 0.7, 1.2, 0, "flesh")
    if blunt then
        local rest = toWalls(x, y, z, dx, dy, 10 * amount, lying and PI or 0.7, 0.8, 3.4, lying and 0 or 0.1, lying and 0.22 or 0.8, 0.6, 1.4)
        spatter(x, y, z, dx, dy, 3.5 * amount * rest, blow(), lying and 0 or 0.1, lying and 0.22 or 0.8, "last")
    else throw(x, y, z, dx, dy, 11 * amount, lying and PI or 0.7, 0.8, 3.4, lying and 0 or 0.1, lying and 0.22 or 0.8, 0.6, 1.4, 10) end
end

-- Run over by a car.
function Effects.run(tile, x, y, z, dx, dy)
    begin(tile, 1)
    low = false
    remember(x, y, z, dx, dy, 3.4)
    puff(x + dx * 0.1, y + dy * 0.1, z, dx * 2.4, dy * 2.4, 3 * HEAD, 0.7)
    fan(x, y, z, dx, dy, 0.2, 7, 1.2, 0.8, 0.7, 1.1, 1, 0.1)
    comeDown(x, y, z, dx, dy, 3.4, 2, 3, 4, 0.35, 1, 1.2, nil)
    throw(x, y, z, dx, dy, 12 * RB.amount(), 0.7, 1.5, 5, 0, 0.8, 0.6, 1.4, 10)
end
