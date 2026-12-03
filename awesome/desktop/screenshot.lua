local awful = require("awful")
local gears = require("gears")
local wibox = require("wibox")
local GLib = require("lgi").GLib
local apps = require("desktop.apps")
local config = require("desktop.config")
local p = require("desktop.theme").palette
local M = {}
local selecting

local function capture(x, y, width, height)
    local dir = apps.path(config.screenshots)
    GLib.mkdir_with_parents(dir, tonumber("700", 8))
    local path = dir .. "/" .. os.date("Screenshot-%Y%m%d-%H%M%S-") .. GLib.get_real_time() % 1000000 .. ".png"
    local argv = { table.unpack(config.screenshot_command) }
    for _, value in ipairs({ "-window", "root", "-crop", ("%dx%d%+d%+d"):format(width, height, x, y), "+repage", path }) do
        argv[#argv + 1] = value
    end
    apps.run(argv, function(_, err, code)
        if code == 0 then apps.notice("Screenshot saved", path)
        else apps.notice("Screenshot failed", err) end
    end)
end

function M.select()
    if selecting or mousegrabber.isrunning() then return end
    if not apps.available(config.screenshot_command) then apps.notice("Screenshot tool unavailable", "Install ImageMagick."); return end
    require("desktop.popup").close()
    selecting = true
    local lines = {}
    for i = 1, 4 do
        lines[i] = wibox({ bg = p.accent, ontop = true, input_passthrough = true, visible = false })
    end
    local grab
    local function finish()
        if mousegrabber.isrunning() then mousegrabber.stop() end
        if grab then awful.keygrabber.stop(grab) end
        for _, line in ipairs(lines) do line.visible = false end
        selecting = nil
    end
    grab = awful.keygrabber.run(function(_, key, event)
        if key == "Escape" and event == "press" then finish() end
    end)
    local start, g
    local function draw(line, x, y, width, height)
        line:geometry({ x = x, y = y, width = width, height = height })
        line.visible = true
    end
    mousegrabber.run(function(cursor)
        if cursor.buttons[3] then finish(); return false end
        if not start then
            if cursor.buttons[1] then
                start, g = { x = cursor.x, y = cursor.y }, mouse.screen.geometry
            end
            return true
        end
        local cx = math.max(g.x, math.min(cursor.x, g.x + g.width - 1))
        local cy = math.max(g.y, math.min(cursor.y, g.y + g.height - 1))
        local x, y = math.min(cx, start.x), math.min(cy, start.y)
        local width, height = math.abs(cx - start.x) + 1, math.abs(cy - start.y) + 1
        if not cursor.buttons[1] then
            finish()
            if width > 2 and height > 2 then
                gears.timer.start_new(0.12, function() capture(x, y, width, height); return false end)
            end
            return false
        end
        draw(lines[1], x, y, width, 2)
        draw(lines[2], x, y + height - 1, width, 2)
        draw(lines[3], x, y, 2, height)
        draw(lines[4], x + width - 1, y, 2, height)
        return true
    end, "crosshair")
end

return M
