-- Where a part of a body is at this moment: the wound has to be on the body, not where the body would be if it stood upright.
--
-- The game does not tell a mod where a bone is. But it answers whether a bone is nearer to a character than some distance, as seen
-- from above. Asked about the stand-in zombie the game keeps for damage nobody dealt (getFakeAttacker, it is not on the map),
-- which can be put anywhere, that gives the exact place of a bone on the floor plan.
-- The height follows from the bones being rigid: a bone of known length that looks this short from above must rise this much. So the heights
-- are added up along the body: from the feet over the knees to the hips, from there up the spine to the head.
-- All this is done once for a hit, never for every frame.
require "RealisticBlood/RB_Core"

local RB = RealisticBlood
local Body = {}
RB.Body = Body

local floor = math.floor
local sin, cos, sqrt, asin, atan2, abs, min, max = math.sin, math.cos, math.sqrt, math.asin, math.atan2, math.abs, math.min, math.max
local PI = math.pi

-- Height is counted in tiles here, like width. One tile is so many floor levels (Model.vectorToWorldCoords of the game).
local LEVELS = 0.61237 / 1.5

-- Numbers of the bones: SkeletonBone of the game, the same as in its ragdoll_anchors.txt.
local PELVIS, SPINE, CHEST, NECK, HEAD = 2, 3, 4, 5, 6
local ARM = { L = { 8, 9 }, R = { 14, 15 } }          -- shoulder, elbow
local LEG = { L = { 20, 21, 22 }, R = { 24, 25, 26 } } -- hip, knee, ankle
local TORSO = { PELVIS, SPINE, CHEST, NECK, HEAD }

-- Distance from the bone before, in tiles, after the sizes of the game's ragdoll. A longer one that is seen replaces it.
local LENGTH = { [SPINE] = 0.1, [CHEST] = 0.16, [NECK] = 0.22, [HEAD] = 0.1, [8] = 0.2, [14] = 0.2, [9] = 0.27, [15] = 0.27,
    [20] = 0.1, [24] = 0.1, [21] = 0.41, [25] = 0.41, [22] = 0.41, [26] = 0.41 }
local seen = {}             -- the longest so far, for the debug log
local lying, samples = {}, 0 -- the longest on bodies that lie flat: after a few of them that is the true length
local size = 1              -- of the skeleton, compared with what is assumed here
local ANKLE = 0.07          -- height of the ankle over the floor
local HEAD_MIDDLE = 0.1     -- from the head bone, which is at its base, to the middle of the head
local UPRIGHT = 0.4 / LEVELS -- the game calls a ragdoll upright while its head is higher than this

-- Height of the hips by pose.
local HIPS = { stands = 0.9, leans = 0.88, kneels = 0.45, ["gets up"] = 0.42, sits = 0.12, crawls = 0.14, falls = 0.55,
    ["lies on its back"] = 0.09, ["lies on its face"] = 0.09 }
-- Without bones: height of the parts in floor levels.
local BY_POSE = {
    stands = { head = 0.62, neck = 0.55, chest = 0.48, belly = 0.4, arm = 0.42, legs = 0.2 },
    kneels = { head = 0.42, neck = 0.37, chest = 0.3, belly = 0.22, arm = 0.26, legs = 0.08 },
    sits = { head = 0.32, neck = 0.27, chest = 0.2, belly = 0.1, arm = 0.14, legs = 0.05 },
    falls = { head = 0.36, neck = 0.33, chest = 0.29, belly = 0.24, arm = 0.26, legs = 0.13 },
    crawls = { head = 0.16, neck = 0.14, chest = 0.1, belly = 0.06, arm = 0.06, legs = 0.05 },
    lies = { head = 0.05, neck = 0.04, chest = 0.05, belly = 0.05, arm = 0.04, legs = 0.04 },
}
BY_POSE["gets up"] = BY_POSE.kneels
BY_POSE["lies on its back"], BY_POSE["lies on its face"] = BY_POSE.lies, BY_POSE.lies
-- Distance from the middle of a lying body towards its head, in tiles.
local ALONG = { head = 0.62, neck = 0.5, chest = 0.3, belly = 0.08, arm = 0.25, legs = -0.4 }

---------------------------------------------------------------- the pose

-- Asks a character something this version of the game may not know.
local function contains(text, part) return string.find(text, part, 1, true) ~= nil end

local function is(chr, name)
    local f = chr[name]
    return f ~= nil and f(chr) == true
end

-- True while the physics of the game moves the body.
function Body.isRagdoll(chr) return is(chr, "isRagdollSimulationActive") end

-- The pose as far as the game says it. That a standing body leans, or one that counts as lying is still going down, only the bones show.
local function poseOf(chr)
    local zombie = instanceof(chr, "IsoZombie")
    if zombie and is(chr, "isSitAgainstWall") or not zombie and is(chr, "isSitting") then return "sits" end
    if zombie and chr:isCrawling() then return "crawls" end
    if chr:isOnFloor() then return chr:isFallOnFront() and "lies on its face" or "lies on its back" end
    if Body.isRagdoll(chr) or is(chr, "isKnockedDown") then return "falls" end
    if zombie and is(chr, "isGettingUp") then return "gets up" end
    if zombie and chr:getVariableBoolean("onknees") then return "kneels" end
    return "stands"
end

local LOW = { crawls = true, ["lies on its back"] = true, ["lies on its face"] = true }

-- Without asking for bones, for what is called often.
function Body.isLow(chr) return chr:isOnFloor() or instanceof(chr, "IsoZombie") and chr:isCrawling() end

---------------------------------------------------------------- the place of a bone seen from above

local FAR = 200             -- from so far away a distance is a coordinate
local gauge = nil           -- the stand-in zombie
local failures = 0
Body.asked = 0              -- questions in this frame
local MOST_ASKED = 700      -- with more targets than that in one frame the others go by the pose

local px, py = {}, {}       -- places found for the present body

local function find(chr, bone, x, y, reach, steps)
    gauge:setX(x + FAR)
    gauge:setY(y)
    local low, high = x - reach, x + reach
    for _ = 1, steps do
        local middle = (low + high) / 2
        if gauge:DoSwingCollisionBoneCheck(chr, bone, x + FAR - middle) then low = middle else high = middle end
    end
    local bx = (low + high) / 2
    gauge:setX(bx)
    gauge:setY(y + FAR)
    low, high = y - reach, y + reach
    for _ = 1, steps do
        local middle = (low + high) / 2
        if gauge:DoSwingCollisionBoneCheck(chr, bone, y + FAR - middle) then low = middle else high = middle end
    end
    Body.asked = Body.asked + steps * 2
    px[bone], py[bone] = bx, (low + high) / 2
end

-- The place of a bone, looked for around the bone it hangs on. Returns how long it looks from above, or nil if that cannot be:
-- then the bones of this model have other numbers.
local function follow(chr, bone, from)
    local length = LENGTH[bone]
    -- once the lengths are known for sure the search is narrower and finer
    local known = samples >= 5
    find(chr, bone, px[from], py[from], known and length * 1.15 + 0.03 or length * 2 + 0.08, 7)
    local dx, dy = px[bone] - px[from], py[bone] - py[from]
    local d = sqrt(dx * dx + dy * dy)
    if d > length * 1.9 + 0.05 then return nil end
    if d > (seen[bone] or 0) then
        seen[bone] = d
        -- it is hardly seen at its full length just now
        if d > length and samples < 5 then LENGTH[bone] = d * 1.05 end
    end
    return d
end

---------------------------------------------------------------- heights

local hz = {}               -- heights found, in tiles above the floor the body is on
local flat = {}

-- How much a bone rises that looks d long from above.
local function rise(bone, d)
    local l = LENGTH[bone]
    return sqrt(max(0, l * l - d * d))
end

-- Of the heights the hips can have over an ankle, the one that fits the pose best: the knee may be above the hips or below.
local function hips(chr, expected)
    local best = nil
    for i = 1, 2 do
        local leg = i == 1 and LEG.L or LEG.R
        if not follow(chr, leg[1], PELVIS) then return nil end
        local thigh = follow(chr, leg[2], leg[1])
        local calf = thigh and follow(chr, leg[3], leg[2])
        if not calf then return nil end
        local t, c = rise(leg[2], thigh), rise(leg[3], calf)
        for k = 1, 3 do
            local h = ANKLE + (k == 1 and c + t or k == 2 and c - t or t - c)
            if h > 0.06 and (not best or abs(h - expected) < abs(best - expected)) then best = h end
        end
    end
    return best or expected
end

-- Finds the bones from the hips up to `last`. Returns false if they make no sense.
local hintX, hintY = nil, nil
local function torso(chr, last)
    local x, y = hintX or chr:getX(), hintY or chr:getY()
    find(chr, PELVIS, x, y, 0.4, 7)
    if abs(px[PELVIS] - x) > 0.38 or abs(py[PELVIS] - y) > 0.38 then find(chr, PELVIS, x, y, 1.6, 8) end
    for i = 2, #TORSO do
        local bone = TORSO[i]
        local d = follow(chr, bone, TORSO[i - 1])
        if not d then return false end
        flat[bone] = d
        if bone == last then break end
    end
    return true
end

-- Adds up the heights of the spine. From above a head that hangs looks like a raised one: how far the back is bent already tells which is likely.
local function stack(from, last)
    hz[PELVIS] = from
    local angle, turn = nil, 0
    for i = 2, #TORSO do
        local bone, under = TORSO[i], TORSO[i - 1]
        local up = asin(min(1, flat[bone] / LENGTH[bone]))   -- 0: straight up
        local sure = 1
        if angle then
            local guess = angle + max(-0.3, min(0.3, turn * 0.6))
            -- 1: it rises, 0: it may as well hang, then it is taken for level, the smallest mistake in both cases
            sure = max(0, min(1, (abs(PI - up - guess) - abs(up - guess)) / 0.5))
            turn = up - angle
        end
        angle = up
        hz[bone] = hz[under] + cos(up) * sure * LENGTH[bone]
        if bone == last then break end
    end
end

-- On a flat body every bone is seen at its full length.
local function learn(last)
    if last ~= HEAD then return end
    samples = samples + 1
    local whole = 0
    for i = 2, #TORSO do
        local bone = TORSO[i]
        lying[bone] = max(lying[bone] or 0, flat[bone])
        whole = whole + lying[bone]
        if samples >= 5 then LENGTH[bone] = max(lying[bone], 0.05) end
    end
    if samples >= 5 then size = max(0.8, min(1.25, whole / 0.58)) end
end

---------------------------------------------------------------- the point of a wound

local point = { x = 0, y = 0, z = 0 }     -- given to the caller, valid until the next question
local BONE_NAME = { head = "head", neck = "neck", chest = "spine1", belly = "spine", arm = "forearm", legs = "calf" }

local function between(a, b, k)
    point.x, point.y = px[a] + (px[b] - px[a]) * k, py[a] + (py[b] - py[a]) * k
    return hz[a] + (hz[b] - hz[a]) * k
end

local function limb(chr, bones, from, z, down)
    local d1 = follow(chr, bones[1], from)
    local d2 = d1 and follow(chr, bones[2], bones[1])
    if not d2 then return false end
    hz[bones[1]] = z
    hz[bones[2]] = max(0.05, z - (down and rise(bones[2], d2) or 0))
    return true
end

-- Which part the attacker aims at, for hits the game gives no part for: the one nearest to the line of the shot.
local AIMED = { "head", "chest", "belly", "legs" }
local function aimed(chr, attacker)
    local a = attacker:getAnimAngleRadians()
    local ax, ay, nx, ny = attacker:getX(), attacker:getY(), -sin(a), cos(a)
    local best, name = 9, "chest"
    for i = 1, 3 do
        local bone = i == 1 and HEAD or i == 2 and CHEST or PELVIS
        local off = abs((px[bone] - ax) * nx + (py[bone] - ay) * ny)
        if off < best - 0.04 then best, name = off, AIMED[i] end
    end
    return name
end

local function measure(chr, part, side, attacker)
    if part == "aim" then part = nil end
    local pose = point.pose
    local last = (part == "chest" or part == "belly" or part == "arm") and NECK or part == "legs" and CHEST or HEAD
    if not torso(chr, last) then return false end
    if not part then part = aimed(chr, attacker) end
    point.part = part
    -- lies it, or is it still going down?
    local dx, dy = px[last] - px[PELVIS], py[last] - py[PELVIS]
    point.hipX, point.hipY, point.axis = px[PELVIS], py[PELVIS], atan2(dy, dx)
    local long = 0
    for i = 2, #TORSO do
        long = long + LENGTH[TORSO[i]]
        if TORSO[i] == last then break end
    end
    local level = min(1, sqrt(dx * dx + dy * dy) / long)
    if LOW[pose] and pose ~= "crawls" then
        local settled = not point.ragdoll and contains(chr:getCurrentStateName() or "", "OnGround")
        if level < (settled and 0.7 or 0.92) then pose = "falls" elseif settled then learn(last) end
    end
    if pose == "stands" and level > 0.45 then pose = "leans" end
    point.pose = pose
    local lies = LOW[pose]
    local base = HIPS[pose] * size
    if pose == "leans" then base = base - 0.06 * level end
    if not lies and pose ~= "stands" and pose ~= "leans" and pose ~= "sits" then
        if chr:isOnFloor() then base = 0.25 end
        base = hips(chr, base)
        if not base then return false end
    end
    stack(base, last)
    if pose == "falls" and Body.isRagdoll(chr) then
        -- the game knows whether the head of a ragdoll is above a certain height
        local top = hz[last] - hz[PELVIS]
        local fit = chr:isOnFloor() and min(base, max(0.09, UPRIGHT + 0.05 - top)) or max(base, UPRIGHT - 0.12 - top)
        if fit ~= base then
            base = fit
            stack(base, last)
        end
    end
    if lies then
        -- a body on the floor is flat, but for the raised chest of one that crawls
        local most = pose == "crawls" and 0.42 or 0.15
        for i = 1, #TORSO do
            local bone = TORSO[i]
            hz[bone] = max(0.09, min(most, hz[bone] or 0.09))
            if bone == last then break end
        end
    end
    local bone, z = nil, nil
    if part == "head" then
        bone = HEAD
        local l = LENGTH[HEAD]
        local k = HEAD_MIDDLE / l
        point.x, point.y = px[HEAD] + (px[HEAD] - px[NECK]) * k, py[HEAD] + (py[HEAD] - py[NECK]) * k
        z = hz[HEAD] + (hz[HEAD] - hz[NECK]) * k
    elseif part == "neck" then
        bone = NECK
        z = between(NECK, HEAD, 0.5)
    elseif part == "chest" then
        bone = CHEST
        z = between(CHEST, NECK, 0.4)
    elseif part == "belly" then
        bone = SPINE
        z = between(PELVIS, SPINE, 0.8)
    elseif part == "arm" then
        local arm = side == "R" and ARM.R or side == "L" and ARM.L or (RB.chance(0.5) and ARM.R or ARM.L)
        bone = arm[2]
        if not limb(chr, arm, NECK, max(0.06, hz[NECK] - 0.06), not lies) then return false end
        z = between(arm[1], arm[2], RB.rnd(0.3, 0.9))
    else
        local leg = side == "R" and LEG.R or side == "L" and LEG.L or (RB.chance(0.5) and LEG.R or LEG.L)
        bone = leg[2]
        local hip = follow(chr, leg[1], PELVIS)
        local thigh = hip and follow(chr, leg[2], leg[1])
        local calf = thigh and follow(chr, leg[3], leg[2])
        if not calf then return false end
        hz[leg[1]] = base
        hz[leg[2]] = (lies or pose == "sits") and 0.08 or min(base, ANKLE + rise(leg[3], calf))
        z = between(leg[2], leg[1], RB.rnd(0, 0.5))
    end
    point.bone, point.boneX, point.boneY = BONE_NAME[part], px[bone], py[bone]
    -- never away from the body
    local ox, oy = point.x - px[bone], point.y - py[bone]
    local off = sqrt(ox * ox + oy * oy)
    if off > 0.3 or off > 0.2 and part ~= "legs" and part ~= "arm" then
        if RB.debug() then print(string.format("[RB] wound %.2f tiles away from the %s bone, moved there", off, point.bone)) end
        point.x, point.y = px[bone], py[bone]
    end
    point.z = max(0.04, z * LEVELS)
    return true
end

---------------------------------------------------------------- the mod Real Limbs

-- With Real Limbs another physics moves the body, and the game knows nothing of it. Its API tells where a part is, height included. It may be
-- missing, switched off, an older one or changed: then the bones are asked as always.
local limbFailures = 0
local function limb3(chr, part)
    local ask = RealLimbs_partPos
    if not ask or limbFailures >= 5 then return nil end
    local ok, x, y, z = pcall(ask, chr, part)
    if not ok then
        limbFailures = limbFailures + 1
        return nil
    end
    if type(x) == "number" and type(y) == "number" and type(z) == "number" then return x, y, z end
    return nil
end

local LIMB = { head = "head", neck = "neck", chest = "chest", belly = "gut" }

---------------------------------------------------------------- does it still move?

-- Hips, head, ankles and elbows: when none of them moves any more the body lies still. What the game says about the place of a character
-- does not tell: it stays behind while the physics carries the body away.
local WATCHED = { PELVIS, HEAD, 22, 26, 9, 15 }
local PARTS = { "pelvis", "head", "footL", "footR", "forearmL", "forearmR" }
local NEAR = 0.045          -- tiles

local function keep(m, i, x, y, z)
    local k = m[i]
    if not k then
        k = {}
        m[i] = k
    end
    k.x, k.y, k.z = x, y, z
end

-- Where the hips are, wherever the physics has carried them.
local function findHips(chr, m)
    local x, y = m.x or chr:getX(), m.y or chr:getY()
    local reach, steps = 0.4, 7
    for try = 1, 3 do
        find(chr, PELVIS, x, y, reach, steps)
        if abs(px[PELVIS] - x) < reach * 0.95 and abs(py[PELVIS] - y) < reach * 0.95 then return end
        if try == 1 then x, y, reach, steps = chr:getX(), chr:getY(), 1.6, 8 else reach, steps = 8, 11 end
    end
end

-- One question for each bone that has stayed where it was. Only what has moved is looked for again: two bones at a time while the body flies or slides, all of
-- them when its hips are still where they were, so that it is known at once when it has stopped.
local function look(chr, m)
    local moved, searched, most = false, 0, 2
    for i = 1, #WATCHED do
        local bone, k, near = WATCHED[i], m[i], false
        if k then
            gauge:setX(k.x)
            gauge:setY(k.y)
            Body.asked = Body.asked + 1
            near = gauge:DoSwingCollisionBoneCheck(chr, bone, NEAR) == true
        end
        if near and i == 1 then most = #WATCHED end
        if not near then
            moved = true
            if searched < most then
                searched = searched + 1
                if i == 1 then findHips(chr, m) else find(chr, bone, m[1].x, m[1].y, 1.3, 8) end
                keep(m, i, px[bone], py[bone])
            end
        end
    end
    m.x, m.y = m[1].x, m[1].y
    return moved
end

-- True if a body has moved since the last time it was asked about. m: what is remembered about it. Sets m.x, m.y: where its hips are now, and m.z: how
-- high, in floor levels, or nil if that is not known.
function Body.moved(chr, m)
    local x, y, z = limb3(chr, "pelvis")
    if x then
        local moved = false
        for i = 1, #PARTS do
            local ax, ay, az = limb3(chr, PARTS[i])
            local k = m[i]
            if ax and (not k or not k.z or abs(ax - k.x) > NEAR or abs(ay - k.y) > NEAR or abs(az - k.z) > 0.03) then
                moved = true
                keep(m, i, ax, ay, az)
            end
        end
        m.x, m.y, m.z = x, y, z
        return moved
    end
    m.z = nil
    if failures < 5 and Body.asked < MOST_ASKED and chr:hasAnimationPlayer() and not chr:isAnimal() then
        if not gauge then gauge = getFakeAttacker() end
        local gx, gy = gauge:getX(), gauge:getY()
        local ok, moved = pcall(look, chr, m)
        gauge:setX(gx)
        gauge:setY(gy)
        if ok then return moved end
        failures = failures + 1
    end
    -- no bones to ask for
    local cx, cy = chr:getX(), chr:getY()
    local moved = not m.cx or abs(cx - m.cx) + abs(cy - m.cy) > 0.02
    m.cx, m.cy, m.x, m.y = cx, cy, cx, cy
    return moved
end

-- By the pose alone: animals, bodies without a model, or if the bones cannot be asked for.
local function byPose(chr, part)
    if not part or part == "aim" then part = "chest" end
    local pose = point.pose
    local x, y = chr:getX(), chr:getY()
    if LOW[pose] then
        local a = chr:getAnimAngleRadians()
        local along = ALONG[part] * ((chr:isFallOnFront() or pose == "crawls") and 1 or -1) * (chr:isAnimal() and 0.6 or 1)
        x, y = x + cos(a) * along, y + sin(a) * along
    end
    point.x, point.y, point.part, point.bone = x, y, part, nil
    point.z = (BY_POSE[pose] or BY_POSE.stands)[part] * (chr:isAnimal() and 0.6 or 1)
end

local function readBones(chr, part, side, attacker)
    if not gauge then gauge = getFakeAttacker() end
    local x, y = gauge:getX(), gauge:getY()
    local ok, found = pcall(measure, chr, part, side, attacker)
    gauge:setX(x)
    gauge:setY(y)
    if not ok then
        -- once is a model that was not ready; again and again is another version of the game
        failures = failures + 1
        return false
    end
    failures = 0
    return found
end

-- A head or an arm can stick through a wall in the picture; its blood stays on the side of the body.
function Body.onItsSide(chr, x, y, z)
    local cx, cy, cz = hintX or chr:getX(), hintY or chr:getY(), chr:getZ()
    local dx, dy, far = RB.normalize(x - cx, y - cy)
    if far < 0.05 then return x, y end
    local free = RB.Path.free(RB.tile(floor(cx), floor(cy), floor(cz + 0.01)), cx, cy, max(z, cz + 0.05), dx, dy, far + 0.06)
    if free >= far + 0.06 then return x, y end
    far = max(0, free - 0.06)
    return cx + dx * far, cy + dy * far
end

-- The point of a part of the body: "head", "neck", "chest", "belly", "arm", "legs", or "aim" for whatever the attacker aims at. side: "L", "R" or nil.
-- Returns a table with x, y, z (world), part, pose, bone (nil if it was guessed by the pose), ragdoll, low (at the floor).
-- hx, hy: where the hips are, if that is known already (Body.moved).
function Body.point(chr, part, side, attacker, hx, hy)
    hintX, hintY = hx, hy
    point.pose, point.ragdoll, point.bone, point.why = poseOf(chr), Body.isRagdoll(chr), nil, nil
    local pose = point.pose
    local why = nil
    if chr:isAnimal() then why = "animal"
    elseif not chr:hasAnimationPlayer() then why = "no model"
    elseif failures >= 5 then why = "the game gives no bones"
    elseif Body.asked > MOST_ASKED then why = "too many targets at once"
    elseif not readBones(chr, part, side, attacker) then why = "bones make no sense" end
    if why then
        point.pose, point.why = pose, why
        byPose(chr, part)
    elseif LIMB[point.part] then
        local _, _, z = limb3(chr, LIMB[point.part])
        if z and abs(z - chr:getZ()) < 1.2 then point.z = max(0.02, z - chr:getZ()) end
    end
    point.low = point.z < 0.19
    point.z = point.z + chr:getZ()
    point.x, point.y = Body.onItsSide(chr, point.x, point.y, point.z)
    hintX, hintY = nil, nil
    return point
end

-- For the debug log: how long the bones have been seen at most.
function Body.lengths()
    local text = ""
    for _, bone in ipairs({ 3, 4, 5, 6, 20, 21, 22, 24, 25, 26, 8, 9, 14, 15 }) do
        if seen[bone] then text = text .. string.format(" %d:%.3f", bone, seen[bone]) end
    end
    return text
end

-- The game makes its stand-in zombie when it is first asked for; that must not happen in the frame of a shot.
function Body.preload()
    gauge = getFakeAttacker()
    -- for the log: how bodies fall in this game
    local core, limbs = getCore(), "no"
    local physics = core.getOptionUsePhysicsHitReaction and core:getOptionUsePhysicsHitReaction()
    if RealLimbs_on then
        local ok, on = pcall(RealLimbs_on)
        limbs = ok and on == true and "on" or "off"
    end
    print("[RB] bodies: ragdoll of the game " .. (physics and "on" or "off") .. ", RealLimbs " .. limbs)
end

function Body.reset()
    gauge, failures, limbFailures = nil, 0, 0
    Body.asked = 0
end

-- True if the body has lost its head or a limb. Only Real Limbs knows that (its own cuts and those of the mods it knows); without it nothing is ever cut off.
local LOST = { "head", "leftArm", "rightArm", "leftForearm", "rightForearm", "leftHand", "rightHand", "leftLeg", "rightLeg", "leftShin", "rightShin", "leftFoot", "rightFoot" }
function Body.severed(chr)
    if not chr or not RealLimbs_isMissing then return false end
    for i = 1, #LOST do
        local fine, gone = pcall(RealLimbs_isMissing, chr, LOST[i])
        if not fine then return false end
        if gone == true then return true end
    end
    return false
end

return Body
