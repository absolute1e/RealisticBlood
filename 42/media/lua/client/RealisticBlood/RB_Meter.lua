-- Counts what the mod costs. Off unless the debug option is on: then a few lines are shown in a corner of the screen
-- and written to console.txt every five seconds.
-- The clock only counts whole milliseconds. The sum over many frames is still right on average.
require "RealisticBlood/RB_Core"

local RB = RealisticBlood
local Meter = { quads = 0, bodies = 0 }
RB.Meter = Meter

local floor = math.floor

local on = false
local started = 0
local logic, draw, frames, quads, bodies, worst, frameCost = 0, 0, 0, 0, 0, 0, 0
local since = 0
local lines = {}

function Meter.start() if on then started = getTimestampMs() end end

function Meter.logic()
    if not on then return end
    local t = getTimestampMs() - started
    logic, frameCost = logic + t, frameCost + t
end

function Meter.draw()
    if not on then return end
    local t = getTimestampMs() - started
    draw, frameCost = draw + t, frameCost + t
end

local function report()
    local n = math.max(1, frames)
    local p, live, visible = RB.Drops.counts()
    lines[1] = "Realistic Blood " .. RB.VERSION .. " | FPS " .. floor(getAverageFPS()) .. " | effects " .. floor(RB.load * 100) .. "%"
    lines[2] = string.format("ms per frame: logic %.2f, drawing %.2f, worst frame ", logic / n, draw / n) .. floor(worst)
    lines[3] = "draw calls " .. floor(quads / n) .. ", bodies drawn again " .. floor(bodies / n)
    lines[4] = "particles " .. p.all .. " (threads " .. p.thread .. ", mist " .. p.puff .. "), limit " .. RB.limits().active
    lines[5] = "marks " .. RB.Store.count(false) .. ", puddles " .. RB.Store.count(true) .. ", still changing " .. live .. ", map chunks on screen " .. visible
    for i = 1, #lines do print("[RB] " .. lines[i]) end
    logic, draw, frames, quads, bodies, worst = 0, 0, 0, 0, 0, 0
end

-- Once a frame, after everything is drawn.
function Meter.frame()
    if not on then
        if RB.debug() then on, since = true, getTimestampMs() end
        Meter.quads, Meter.bodies = 0, 0
        return
    end
    frames = frames + 1
    quads, bodies = quads + Meter.quads, bodies + Meter.bodies
    if frameCost > worst then worst = frameCost end
    Meter.quads, Meter.bodies, frameCost = 0, 0, 0
    if getTimestampMs() - since > 5000 then
        since = getTimestampMs()
        report()
        on = RB.debug()
    end
    local text = getTextManager()
    for i = 1, #lines do text:DrawString(UIFont.Small, 80, 80 + i * 18, lines[i], 1, 1, 1, 1) end
end
