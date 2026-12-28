-- Draws the live blood: puddles and marks under bodies and characters, drops in front of everything.
require "RealisticBlood/RB_Wounds"
require "RealisticBlood/RB_Bodies"

local RB = RealisticBlood
local Bodies = RB.Bodies
local Render = {}
RB.Render = Render

local floor, abs, sqrt, min, max, atan2 = math.floor, math.abs, math.sqrt, math.min, math.max, math.atan2
local PI = math.pi

-- An image has one depth, the floor under it slopes away: the near half of a floor mark would sink into
-- the floor. So it is pulled towards the camera, by just as much as its height on the screen needs and no
-- more, or it would show through bodies and walls. 128 pixels of height are one tile in x and in y.
local MIN_LIFT, MAX_LIFT = 0.02, 0.13
local FACE_LIFT = 0.08

local images = nil
local color = nil

local function image(name, w, h)
    local sprite = IsoSprite.CreateSprite(IsoSpriteManager.instance)
    sprite:LoadSingleTexture("media/textures/RB/RB_" .. name .. ".png")
    return { source = sprite, sprite = IsoSpriteInstance.new(sprite), w = w, h = h, sizes = {} }
end

local function load()
    color = ColorInfo.new(1, 1, 1, 1)
    local function set(name, last, w, h)
        local list = {}
        for i = 0, last do list[i] = image(name .. "_" .. i, w, h) end
        return list
    end
    images = {
        streak = set("streak", 15, 32, 32), drop = image("drop", 32, 32), flesh = set("flesh", 2, 32, 32),
        spot = set("spot", 3, 64, 32), tail = set("tail", 15, 64, 32),
        disc = image("disc", 64, 64), deep = image("deep", 64, 64), shine = set("shine", 2, 64, 64),
        soft = set("soft", 3, 64, 64), ragged = set("ragged", 3, 64, 64),
        wall = { set("wallE", 2, 32, 32), set("wallS", 2, 32, 32) },
        wallTail = { set("wallTailE", 7, 32, 32), set("wallTailS", 7, 32, 32) },
        run = set("run", 2, 16, 64), bead = image("drop", 32, 32),
    }
    -- images that are drawn in ever new sizes
    images.bead.stretches = true
    for i = 0, 2 do images.run[i].stretches = true end
end

-- Sets plain textured drawing with normal transparency and leaves the depth buffer untouched.
local function begin()
    renderIsoCircle(0, 0, 0, 0, 0, 1, 1, 1, 1, 1)
    getRenderer():glDepthMask(false)
end

local function finish() getRenderer():glDepthMask(true) end

-- The game compares the depth of an image with the world only for some kinds of objects. An image drawn
-- for no object, as this mod did before, gets a depth counted from its own map chunk instead of the
-- camera and so ends up in front of everything: walls, roofs, bodies, the player. Bits of flesh are
-- drawn with the right depth, so one such object, taken out of the world at once, stands in for all blood.
local carrier = nil

local function makeCarrier()
    carrier = IsoZombieGiblets.new(getCell())
    carrier:removeFromWorld()
    carrier:removeFromSquare()
end

-- Draws an image centred on a point of the world. lift moves it towards the camera in depth only.
-- For a moving object the game itself shifts the image by half its width and its whole height.
local function draw(img, x, y, z, sx, sy, lift)
    img.sprite:setScale(sx, sy)
    img.sprite:render(carrier, x + lift, y + lift, z, IsoDirections.N, 0, 64 * lift - img.h * sy / 2, color, false)
end

---------------------------------------------------------------- lists
-- What lies on the floor changes slowly, so the list of images is rebuilt only a few times a second
-- and just replayed on every frame. The work of a rebuild is spread evenly over many frames, or each
-- one would be felt as a jerk. One list per local player.

local REBUILD_BUSY, REBUILD_QUIET = 0.15, 0.5   -- seconds from one rebuild to the next
local FRAMES_BUSY, FRAMES_QUIET = 8, 24         -- frames over which one is spread
local MIN_ITEMS = 60                            -- fewest items looked at in a frame
local lists = {}

-- Every size of an image that is used gets a sprite of its own, so that nothing has to be set up again
-- when a list is replayed.
local function sized(img, sx, sy)
    local a, b = floor(sx * 128 + 0.5), floor(sy * 128 + 0.5)
    local key = a * 4096 + b
    local sprite = img.sizes[key]
    if not sprite then
        sprite = IsoSpriteInstance.new(img.source)
        sprite:setScale(a / 128, b / 128)
        img.sizes[key] = sprite
    end
    return sprite, b / 128
end

-- ox, oy: shift on the screen in pixels.
-- Without a lift the one for a mark on the floor is used.
local function put(list, img, x, y, z, sx, sy, lift, r, g, b, a, ox, oy)
    lift = lift or max(MIN_LIFT, min(MAX_LIFT, img.h * sy / 128 + 0.01))
    local n = list.n + 1
    list.n = n
    local e = list[n]
    if not e then
        e = { color = ColorInfo.new(1, 1, 1, 1) }
        list[n] = e
    end
    e.x, e.y, e.z = x + lift, y + lift, z
    if img.stretches then
        e.sprite, e.sx, e.sy = img.sprite, sx, sy
    else
        e.sprite, sy = sized(img, sx, sy)
        e.sx = nil
    end
    e.ox, e.oy = -(ox or 0), 64 * lift - img.h * sy / 2 - (oy or 0)
    e.color:set(r, g, b, a)
end

-- Whether a point can be on the screen at the present zoom. The camera may be some tiles off the player.
local halfWide, halfHigh = 30, 30

local function measureScreen(pi)
    local zoom = getCore():getZoom(pi)
    halfWide = getCore():getScreenWidth() * zoom / 128 + 12
    halfHigh = getCore():getScreenHeight() * zoom / 64 + 16
end

local function near(x, y, px, py)
    local dx, dy = x - px, y - py
    return abs(dx - dy) < halfWide and abs(dx + dy) < halfHigh
end

local function mix(a, b, k) return a + (b - a) * k end

-- Fresh blood is bright red and turns brownish red while it dries. The same for puddles, drops and walls.
local function drying(born) return min(1, max(0, RB.now - born) / RB.drySeconds()) end

-- How dark absorbed blood has become: 0 right away, half after a tenth of the drying time.
local function darkness(born) return 1 - 1 / (1 + max(0, RB.now - born) / (RB.drySeconds() * 0.1)) end

---------------------------------------------------------------- blood in the ground

local function listSoaked(list, c, light, fresh)
    local mat = c.mat
    local k = min(1, c.s / 0.35)
    local dark = darkness(c.born)
    local img = mat.look == "ragged" and images.ragged[c.look] or images.soft[c.look]
    local s = 0.11 + 0.2 * k
    local f, d = mat.fresh, mat.dark
    put(list, img, c.px, c.py, c.z, s, s * 0.6, nil, mix(f[1], d[1], dark) * light.r, mix(f[2], d[2], dark) * light.g,
        mix(f[3], d[3], dark) * light.b, (0.35 + 0.35 * k) * (1 - c.wash))
end

---------------------------------------------------------------- puddles
-- A puddle is thin at its edge, where the floor shows through, and thicker inside. It has a lip
-- that catches light on its far side, a body, a deeper middle, and reflections. Every layer is drawn for
-- the whole puddle before the next one, so the cells melt into one smooth shape.

local DISC = 28.5   -- radius of the disc in its image
local RADIUS = 10   -- radius of a cell's disc on the screen, in pixels

local function disc(list, img, c, radius, light, r, g, b, a, ox, oy)
    local s = radius / DISC
    put(list, img, c.px, c.py, c.z, s, s / 2, nil, r * light.r, g * light.g, b * light.b, a, ox, oy)
end

local THIN = 0.12   -- less than this counts as bare floor next to a puddle

-- Absorbed blood, and finding which cells carry a thick layer and how far they are from the edge.
local function listCell(list, c, view)
    if c.tz > view.pz or not c.inWet or not near(c.x, c.y, view.px, view.py) then return end
    local light = RB.light(c.tile, view.player)
    if not light.seen then return end
    Bodies.mark(list.zone, c.tile)
    local fresh = RB.Fluid.freshness(c)
    if c.s > (c.mat.look == "smooth" and 0.09 or 0.03) then listSoaked(list, c, light, fresh) end
    if c.v <= 0.06 then return end
    -- 0 at the edge, 1 next to it, 2 further in. Settled cells keep their value for a while.
    c.checkDepth = not c.depthUntil or RB.now >= c.depthUntil or c.depthUntil > RB.now + 5
    if c.checkDepth then
        local links = RB.Fluid.links(c)
        local depth = 2
        for k = 1, 8 do
            local n = links[k]
            if not n or n.v < THIN then
                depth = 0
                break
            end
        end
        c.depth = depth
        -- only the edge on the far side shows its lip
        local a, b = links[2], links[4]
        c.far = depth == 0 and (not a or a.v < THIN or not b or b.v < THIN)
        c.depthUntil = RB.now - c.touched < 2 and 0 or RB.now + 2 + c.shine
    end
    c.light, c.fresh = light, fresh
    c.radius = RADIUS * c.size * sqrt(min(1, c.v / (c.mat.drain and 0.9 or 0.36)))
    -- Puddles are not one flat colour: broad lighter and darker patches.
    local tone = 0.84 + 0.32 * RB.noise(c.cx / 4.5 + 11, c.cy / 4.5 + 5)
    local old = drying(c.born)
    c.r, c.g, c.b = (0.46 - 0.17 * old) * tone, (0.022 + 0.012 * old) * tone, (0.02 - 0.002 * old) * tone
    c.keep = 1 - c.wash
    local thick = view.thick
    thick[#thick + 1] = c
end

-- The lit lip on the far side.
local function listEdge(list, c)
    if c.checkDepth and c.depth == 2 then
        local links = c.links
        for k = 1, 4 do
            if links and links[k] and (links[k].depth or 0) == 0 then
                c.depth = 1
                break
            end
        end
    end
    if c.far and c.depth == 0 and c.fresh > 0.3 then
        local gloss = c.mat.gloss * min(1, (c.fresh - 0.3) * 2)
        disc(list, images.disc, c, c.radius, c.light, c.r + 0.25 * gloss, 0.02 + 0.07 * gloss, 0.02 + 0.06 * gloss, 0.4 * c.keep, -0.4, -0.6)
    end
end

local function listBody(list, c)
    -- The middle needs only every second cell, but on soft ground the layer is thin and uneven.
    local soft = c.mat.look ~= "smooth"
    if c.depth < 2 or soft or (c.cx + c.cy) % 2 == 0 then
        local radius = c.depth == 2 and not soft and RADIUS * 1.1 or max(1, c.radius - 0.6)
        disc(list, images.disc, c, radius, c.light, c.r, c.g, c.b, (c.depth == 0 and 0.42 or c.depth == 1 and 0.55 or 0.72) * c.keep, 0.2, 0.3)
    end
end

-- Darker towards the middle, where it is deep. Reflections slide over the surface when the view moves.
local function listTop(list, c, view)
    if c.depth ~= 2 then return end
    if (c.cx + c.cy) % 2 == 0 then
        disc(list, images.deep, c, 15, c.light, c.r * 0.66, 0.007, 0.008, 0.26 * c.keep)
    end
    if c.look <= 1 and c.fresh > 0.45 then
        local k = RB.noise(c.cx / 3.4 - view.px * 1.7, c.cy / 3.4 - view.py * 1.7) - 0.42
        if k > 0 then
            local light = c.light
            put(list, images.shine[c.cx % 3], c.px, c.py, c.z, 0.42, 0.25, nil, 0.95 * light.r, 0.72 * light.g, 0.7 * light.b,
                min(0.42, k * 1.3) * c.mat.gloss * min(1, (c.fresh - 0.45) * 2.5) * c.keep)
        end
    end
end

---------------------------------------------------------------- drops on the floor and on furniture

local function listSpot(list, s, view)
    if s.tile.z > view.pz or not near(s.x, s.y, view.px, view.py) then return end
    local light = RB.light(s.tile, view.player)
    if not light.seen then return end
    Bodies.mark(list.zone, s.tile)
    local alpha = RB.Drops.spotAlpha(s)
    local lift = s.onObject and 0.12 or nil
    local mat = s.mat
    if s.cloud then
        -- blood spreading in water
        local k = 0.16 * s.scale + min(0.5, (RB.now - s.born) * 0.12)
        put(list, images.soft[s.look], s.x, s.y, s.z, k, k / 2, lift, 0.4 * light.r, 0.03 * light.g, 0.03 * light.b, 0.55 * alpha)
    elseif s.flesh then
        put(list, images.flesh[s.look % 3], s.x, s.y, s.z, 0.24 * s.scale, 0.2 * s.scale, lift,
            0.5 * light.r, 0.1 * light.g, 0.09 * light.b, alpha)
    elseif mat and mat.look ~= "smooth" then
        -- soaked in at once: smaller, matt, and it keeps getting darker
        local dark = darkness(s.born)
        local f, d = mat.fresh, mat.dark
        local k = 0.2 * s.scale
        local img = images.spot[s.look % 4]
        if s.long then img, k = images.tail[s.dir], 0.34 * s.scale * s.stretch end
        put(list, img, s.x, s.y, s.z, k, k, lift, mix(f[1], d[1], dark) * light.r, mix(f[2], d[2], dark) * light.g,
            mix(f[3], d[3], dark) * light.b, 0.8 * alpha)
    else
        local old = drying(s.born)
        local img, k = images.spot[s.look], 0.25 * s.scale
        if s.long then img, k = images.tail[s.dir], 0.44 * s.scale * s.stretch end
        put(list, img, s.x, s.y, s.z, k, k, lift,
            (0.46 - 0.17 * old) * light.r, (0.022 + 0.01 * old) * light.g, 0.019 * light.b, 0.88 * alpha)
    end
end

---------------------------------------------------------------- walls and sides of things

local RUN_PIECE = 0.3   -- longest piece of a run, in floor levels
local RUN_LENGTH = 61   -- pixels of the run image that are filled

local function listFace(list, m, view)
    if floor(m.bottom + 0.01) > view.pz or not near(m.x, m.y, view.px, view.py) then return end
    local light = RB.light(m.tile, view.player)
    if not light.seen then return end
    -- The wall itself is hidden so that the player can be seen: hide its blood as well.
    if m.wall and (light.hidden == 3 or light.hidden == (m.axis == 1 and 2 or 1)) then return end
    local alpha = RB.Faces.alpha(m)
    if alpha <= 0 then return end
    Bodies.mark(list.zone, m.tile)
    local old = drying(m.born)
    local r, g, b = (0.46 - 0.17 * old) * light.r, (0.022 + 0.01 * old) * light.g, 0.019 * light.b
    local lift = FACE_LIFT
    if m.len > 0.004 then
        -- The higher a point of a wall, the nearer it is. So a run hangs from its upper end, and a long one
        -- is put together from pieces, or its lower part would be in front of whoever stands at the wall.
        local pieces = max(1, math.ceil(m.len / RUN_PIECE))
        local length = m.len / pieces
        for i = 0, pieces - 1 do
            local pixels = (length + (i > 0 and 0.012 or 0)) * 192
            put(list, images.run[m.look], m.x, m.y, m.z - i * length, 0.42 + 0.28 * m.size, pixels / RUN_LENGTH, lift, r, g, b,
                0.82 * alpha, 0, pixels / 2 - (i > 0 and 2.3 or 0))
        end
        if m.volume > 0.004 or m.len < m.z - m.bottom - 0.01 then
            -- the bead at the lower end
            local s = 0.17 + min(0.14, m.volume * 0.9)
            put(list, images.bead, m.x, m.y, m.z - m.len, s * 0.9, s * 1.25, lift, r * 1.15, g, b, 0.95 * alpha)
        end
    end
    local img, s = images.wall[m.axis][m.look], 0.36 * m.size
    if m.long then img, s = images.wallTail[m.axis][m.dir], 0.62 * m.size end
    put(list, img, m.x, m.y, m.z, s, s, lift, r, g, b, 0.92 * alpha)
end

---------------------------------------------------------------- putting the lists together

-- Marks that came after a rebuild began are not part of it; until the next one they are drawn from the
-- live list. The same goes for runs, which move all the time.
local function restingFace(list, m, view)
    if not m.run and (m.rests or -1) <= view.at then listFace(list, m, view) end
end

local function oldSpot(list, s, view)
    if s.born <= view.at then listSpot(list, s, view) end
end

-- Every layer goes through all its items before the next one starts.
local LAYERS = {
    { items = function() return RB.Faces.marks() end, add = restingFace },
    { items = function() return RB.Drops.spots() end, add = oldSpot },
    { items = function() return RB.Fluid.wet() end, add = listCell },
    { items = function(view) return view.thick end, add = listEdge },
    { items = function(view) return view.thick end, add = listBody },
    { items = function(view) return view.thick end, add = listTop },
}

-- zone: where the blood of the list is, to find the bodies that lie in it
local function newList() return { n = 0, zone = Bodies.newZone() } end

local function startBuild(view)
    local busy = view.changes ~= RB.Fluid.changes
    local all = #RB.Faces.marks() + #RB.Drops.spots() + #RB.Fluid.wet() * 4
    view.portion = max(MIN_ITEMS, math.ceil(all / (busy and FRAMES_BUSY or FRAMES_QUIET)))
    view.at, view.changes, view.removed = RB.now, RB.Fluid.changes, RB.removed
    view.layer, view.next, view.thick = 1, 1, {}
    view.back.n = 0
    Bodies.clear(view.back.zone)
    measureScreen(view.player)
end

local function build(view)
    -- Something was removed and the lists moved up: items would be skipped, so start again.
    if view.removed ~= RB.removed then startBuild(view) end
    local left, back = view.portion, view.back
    while left > 0 do
        local layer = LAYERS[view.layer]
        local items, add = layer.items(view), layer.add
        local last = min(#items, view.next + left - 1)
        for i = view.next, last do add(back, items[i], view) end
        left = left - max(1, last - view.next + 1)
        if last < #items then
            view.next = last + 1
        else
            view.layer, view.next = view.layer + 1, 1
            if view.layer > #LAYERS then
                view.front, view.back = back, view.front
                view.frontAt, view.layer = view.at, 0
                return
            end
        end
    end
end

local function listLive(view)
    local live, since = view.live, view.frontAt
    live.n = 0
    -- one common zone, or a body near both kinds of marks would be drawn once too often
    live.zone = view.front.zone
    if RB.Faces.running() > 0 or RB.Faces.changed > since then
        local marks = RB.Faces.marks()
        for i = 1, #marks do
            local m = marks[i]
            if m.run or (m.rests or -1) > since then listFace(live, m, view) end
        end
    end
    local spots = RB.Drops.spots()
    for i = #spots, 1, -1 do
        if spots[i].born <= since then break end
        listSpot(live, spots[i], view)
    end
end

local function groundLists(pi, player)
    local view = lists[pi]
    if not view then
        view = { player = pi, front = newList(), back = newList(), live = { n = 0 }, layer = 0, at = -100, frontAt = -1, changes = -1 }
        lists[pi] = view
        measureScreen(pi)
    end
    view.px, view.py, view.pz = player:getX(), player:getY(), floor(player:getZ() + 0.01)
    if view.layer == 0 then
        local wait = view.changes == RB.Fluid.changes and REBUILD_QUIET or REBUILD_BUSY
        if RB.now - view.at >= wait or view.at > RB.now then startBuild(view) end
    end
    if view.layer > 0 then build(view) end
    listLive(view)
    return view
end

local function drawList(list)
    local north = IsoDirections.N
    for i = 1, list.n do
        local e = list[i]
        local sprite = e.sprite
        if e.sx then sprite:setScale(e.sx, e.sy) end
        sprite:render(carrier, e.x, e.y, e.z, north, e.ox, e.oy, e.color, false)
    end
end

---------------------------------------------------------------- air

local function drawAir(pi, px, py, pz)
    local air = RB.Drops.air()
    for i = 1, #air do
        local d = air[i]
        if d.z < pz + 1 and near(d.x, d.y, px, py) then
            local light = RB.light(d.tile, pi)
            if light.seen then
                if d.flesh then
                    color:set(0.55 * light.r, 0.1 * light.g, 0.09 * light.b, 1)
                    draw(images.flesh[d.look], d.x, d.y, d.z, 0.24 * d.size, 0.24 * d.size, 0.05)
                else
                    -- speed on the screen, in pixels per second
                    local sx = (d.vx - d.vy) * 64
                    local sy = (d.vx + d.vy) * 32 - d.vz * 192
                    local speed = sqrt(sx * sx + sy * sy)
                    local mist = d.size < 0.52
                    color:set(0.5 * light.r, 0.025 * light.g, 0.02 * light.b, mist and 0.5 or 0.95)
                    if speed > 70 then
                        local k = floor(atan2(sy, sx) / PI * 16 + 16.5) % 16
                        local s = d.size * min(0.62, 0.26 + speed / 1100)
                        draw(images.streak[k], d.x, d.y, d.z, s, s, 0.05)
                    else
                        draw(images.drop, d.x, d.y, d.z, 0.26 * d.size, 0.26 * d.size, 0.05)
                    end
                end
            end
        end
    end
end

function Render.ground(playerIndex)
    if #RB.Fluid.wet() == 0 and #RB.Drops.spots() == 0 and #RB.Faces.marks() == 0 then return end
    local player = getSpecificPlayer(playerIndex)
    if not player then return end
    if not images then load() end
    if not carrier then makeCarrier() end
    local view = groundLists(playerIndex, player)
    if view.front.n + view.live.n == 0 then return end
    begin()
    drawList(view.front)
    drawList(view.live)
    finish()
    Bodies.draw(view.front.zone, playerIndex, floor(player:getZ()), near, view.px, view.py)
end

-- A body has just become a picture on the floor.
function Render.bodySpawned(body)
    for _, view in pairs(lists) do
        Bodies.spawned(view.front.zone, body)
        Bodies.spawned(view.back.zone, body)
    end
end

function Render.air()
    if #RB.Drops.air() == 0 then return end
    local player = getPlayer()
    if not player then return end
    if not images then load() end
    if not carrier then makeCarrier() end
    begin()
    drawAir(player:getPlayerNum(), player:getX(), player:getY(), floor(player:getZ() + 0.01))
    finish()
end

function Render.reset() lists, carrier = {}, nil end
