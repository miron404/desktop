local root_dir = debug.getinfo(1, "S").source:sub(2):match("^(.*)/[^/]+$")
package.path = root_dir .. "/?.lua;" .. root_dir .. "/?/init.lua;" .. package.path

local awful = require("awful")
local gears = require("gears")
local naughty = require("naughty")
require("awful.autofocus")

local config = require("desktop.config")
require("desktop.theme")
local apps = require("desktop.apps")
local windows = require("desktop.windows")
local keyboard = require("desktop.keyboard")
local dock = require("desktop.dock")
local panel = require("desktop.panel")
local menus = require("desktop.menus")
local popup = require("desktop.popup")
local wallpaper = require("desktop.wallpaper")
local stats = require("desktop.stats")
local indicators = require("desktop.indicators")
local files = require("desktop.files")
local screenshot = require("desktop.screenshot")

if awesome.startup_errors then apps.notice("AwesomeWM startup error", awesome.startup_errors) end
local reporting
awesome.connect_signal("debug::error", function(err)
    io.stderr:write(tostring(err), "\n")
    if reporting then return end
    reporting = true
    naughty.notify({ preset = naughty.config.presets.critical, title = "AwesomeWM error", text = tostring(err) })
    reporting = false
end)

root.cursor("left_ptr")
root.buttons(gears.table.join(awful.button({}, 1, popup.close),
    awful.button({}, 3, function() files.menu(mouse.screen) end)))
client.connect_signal("button::press", popup.close)
local mod = config.modkey
local function snap(column, row) return function() windows.snap(client.focus, column, row) end end
local function shortcut(name, callback)
    local binding = config.keys[name]
    if not binding or not binding[1] then return {} end
    local modifiers = {}
    for i = 2, #binding do
        modifiers[#modifiers + 1] = binding[i] == "mod" and mod or binding[i]
    end
    return awful.key(modifiers, binding[1], callback)
end

local global = gears.table.join(
    shortcut("switch", function() windows.alt_tab(false) end),
    shortcut("switch_back", function() windows.alt_tab(true) end),
    shortcut("terminal", function() apps.spawn(config.terminal) end),
    shortcut("layout", function() windows.layout(awful.screen.focused()) end),
    shortcut("launcher", function() menus.launcher(awful.screen.focused()) end),
    shortcut("left", snap(1, nil)), shortcut("right", snap(2, nil)),
    shortcut("top", snap(nil, 1)), shortcut("bottom", snap(nil, 2)),
    shortcut("top_left", snap(1, 1)), shortcut("top_right", snap(2, 1)),
    shortcut("bottom_left", snap(1, 2)), shortcut("bottom_right", snap(2, 2)),
    shortcut("language", keyboard.next),
    shortcut("screenshot", screenshot.select),
    shortcut("volume_up", function() stats.volume(5) end),
    shortcut("volume_down", function() stats.volume(-5) end),
    shortcut("mute", function() stats.volume() end),
    shortcut("restart", awesome.restart)
)

for i = 1, math.min(#config.tags, 9) do
    global = gears.table.join(global,
        awful.key({ mod }, "#" .. (i + 9), function()
            local t = awful.screen.focused().tags[i]
            if t then t:view_only() end
        end),
        awful.key({ mod, "Shift" }, "#" .. (i + 9), function()
            local c = client.focus
            local t = c and c.screen.tags[i]
            if t then c:move_to_tag(t) end
        end))
end
root.keys(global)
windows.start(gears.table.join(
    shortcut("close", function(c) c:kill() end),
    shortcut("maximize", function(c) c.maximized = not c.maximized; c:raise() end),
    shortcut("minimize", function(c) c.minimized = true end),
    shortcut("fullscreen", function(c) c.fullscreen = not c.fullscreen; c:raise() end),
    shortcut("floating", awful.client.floating.toggle)
))
keyboard.start()
dock.start()
panel.start()
files.start()
stats.start()
screen.connect_signal("property::geometry", wallpaper.apply)
awful.screen.connect_for_each_screen(function(s)
    awful.tag(config.tags, s, awful.layout.suit.floating)
    wallpaper.apply(s)
    panel.attach(s, menus, indicators.attach)
    files.attach(s)
    dock.attach(s)
end)
