-- Exercise real Wibox layout and rendering without the Awesome C drawin backend.
package.path = "./awesome/?.lua;/usr/share/awesome/lib/?.lua;/usr/share/awesome/lib/?/init.lua;" .. package.path

local callbacks = {}
local function connect() end
awesome = {
    connect_signal = function(signal, callback)
        callbacks[signal] = callbacks[signal] or {}
        table.insert(callbacks[signal], callback)
    end,
    emit_signal = function(signal, ...)
        for _, callback in ipairs(callbacks[signal] or {}) do callback(...) end
    end,
    xkb_get_layout_group = function() return 0 end,
}
local s = { geometry = { x = 0, y = 0, width = 1920, height = 1080 }, valid = true, index = 1,
    get_all_clients = function() return {} end, connect_signal = connect }
screen = { primary = s, connect_signal = connect }
mouse = { screen = s, coords = function() return { x = 1870, y = 16 } end }
client = { connect_signal = connect }
drawin = { set_index_miss_handler = connect, set_newindex_miss_handler = connect }
s.tags = {}
for i = 1, 5 do
    s.tags[i] = { name = tostring(i), selected = i == 1, clients = function() return {} end }
end

local function box(args)
    args.geometry = function(self, data) for key, value in pairs(data) do self[key] = value end end
    args.struts = connect
    args.buttons = connect
    return args
end
package.loaded.naughty = { notify = connect }
package.loaded.awful = {
    button = function(mods, button, action) return {{ mods = mods, button = button, action = action }} end,
    tooltip = connect,
    tag = { attached_connect_signal = connect },
    wibar = box,
}
local lgi = require("lgi")
local Gdk = lgi.require("Gdk", "3.0")
-- Gtk.IconTheme.new() can load themed icons without an X11 connection.
pcall(lgi.require, "Gtk", "3.0")
local gears = require("gears")
local real_wibox = require("wibox")
local boxes = {}
package.loaded.wibox = setmetatable({}, {
    __index = real_wibox,
    __call = function(_, args)
        local view = box(args)
        boxes[#boxes + 1] = view
        return view
    end,
})
local cairo, GLib = lgi.cairo, lgi.GLib
awesome.pixbuf_to_surface = function(_, filename)
    local pixbuf = assert(lgi.GdkPixbuf.Pixbuf.new_from_file(filename))
    local image = cairo.ImageSurface.create(cairo.Format.ARGB32, pixbuf.width, pixbuf.height)
    local context = cairo.Context(image)
    Gdk.cairo_set_source_pixbuf(context, pixbuf, 0, 0)
    context:paint()
    return image
end
local canvas = cairo.ImageSurface.create(cairo.Format.ARGB32, 1920, 1080)
local cr = cairo.Context(canvas)
gears.wallpaper.maximized = function(image)
    cr:set_source_surface(image, 0, 0)
    cr:paint()
end
local delayed = {}
gears.timer.delayed_call = function(callback) delayed[#delayed + 1] = callback end
local config = require("desktop.config")
config.fixture = true
config.dock.autohide = false
local folder = assert(GLib.dir_make_tmp("awesome-widget-test-XXXXXX"))
config.desktop.folder = folder
assert(GLib.mkdir_with_parents(folder .. "/Projects", 448) == 0)
local function fixture_file(name, content)
    local file = assert(io.open(folder .. "/" .. name, "w"))
    file:write(content)
    file:close()
end
fixture_file("Notes.txt", "Notes")
fixture_file("Terminal.desktop",
    "[Desktop Entry]\nType=Application\nName=Terminal\nExec=xmessage Test\nIcon=utilities-terminal\n")
local stats = require("desktop.stats")
local indicators = require("desktop.indicators")
local menus = require("desktop.menus")
local popup = require("desktop.popup")
local p = require("desktop.theme").palette
stats.start()
require("desktop.wallpaper").apply(s)
require("desktop.panel").attach(s, menus, indicators.attach)
require("desktop.dock").attach(s)
local dock = boxes[#boxes]
for _, callback in ipairs(delayed) do callback() end
local files = require("desktop.files")
files.attach(s)
local desktop_icons = boxes[#boxes]
local loop = GLib.MainLoop()
files.start()
GLib.timeout_add(GLib.PRIORITY_DEFAULT, 25, function()
    if not desktop_icons.visible then return true end
    loop:quit()
    return false
end)
GLib.timeout_add(GLib.PRIORITY_DEFAULT, 1500, function() loop:quit(); return false end)
loop:run()
assert(desktop_icons.visible, "GIO did not enumerate the fixture desktop")
os.remove(folder .. "/Notes.txt")
os.remove(folder .. "/Terminal.desktop")
os.remove(folder .. "/Projects")
os.remove(folder)

local function draw(view, y, width, height)
    cr:save()
    cr:translate(view.x or 0, y)
    cr:set_source(gears.color(view.bg or p.panel))
    cr:rectangle(0, 0, width, height)
    cr:fill()
    cr:set_source(gears.color(p.fg))
    real_wibox.widget.draw_to_cairo_context(view.widget, cr, width, height)
    cr:restore()
end
draw(s.desktop_panel.bar, 0, 1920, 36)
draw(dock, 1080 - 62, 1920, 62)
draw(desktop_icons, desktop_icons.y, desktop_icons.width, desktop_icons.height)
if arg[1] then canvas:write_to_png(arg[1]) end

-- Exercise all builder methods and both populated and absent battery state.
menus.calendar(s)
local calendar = boxes[#boxes]
assert(real_wibox.widget.draw_to_image_surface(calendar.widget, calendar.width, calendar.height))
menus.launcher(s)
local launcher = boxes[#boxes]
draw(launcher, launcher.y, launcher.width, launcher.height)
if arg[2] then canvas:write_to_png(arg[2]) end
menus.themes(s, "left")
local themes = boxes[#boxes]
draw(themes, themes.y, themes.width, themes.height)
files.menu(s)
local desktop = boxes[#boxes]
draw(desktop, desktop.y, desktop.width, desktop.height)
assert(popup.is_open("desktop-menu"))
popup.close()
stats.profile("performance")
stats.volume(-5)
assert(stats.data.profile == "performance" and stats.data.volume == 59)
stats.data.battery = nil
awesome.emit_signal("desktop::stats", stats.data)
draw(s.desktop_panel.bar, 0, 1920, 36)
print("Real Wibox rendered panel, dock and menus at 1920×1080 via Cairo (no X11).")

-- Exercise the desktop bindings using real Wibox layout and synthetic pointer samples.
local pos, track
mouse.coords = function() return pos end
mousegrabber = { isrunning = function() return false end, run = function(cb) track = cb end }
local function press(x, y, button, modifier)
    pos = { x = x, y = y }
    for _, binding in ipairs(desktop_icons.widget:buttons()) do
        if binding.button == button and binding.mods[1] == modifier then binding.action(); return end
    end
    error("Missing desktop binding")
end
local function drag_to(x, y)
    assert(track({ x = x, y = y, buttons = { true } }))
    assert(not track({ x = x, y = y, buttons = { false } }))
end
local function saved(name)
    local uri = lgi.Gio.File.new_for_path(folder .. "/" .. name):get_uri()
    return require("desktop.state").get("position-" .. uri:gsub(".", function(c) return ("%02x"):format(c:byte()) end))
end
press(260, 228, 1)
drag_to(15, 58)
press(40, 87, 1)
drag_to(248, 87)
assert(saved("Projects") == "2,0" and saved("Notes.txt") == "2,1", "Group move after rectangle selection")
press(248, 87, 4, "Control")
assert(require("desktop.state").get("desktop-icon-size") == tostring(config.desktop.icon_size + 8))
local activated
local test_client = { valid = true, isvisible = function() return true end,
    emit_signal = function(_, signal) activated = signal end }
require("desktop.windows").activate(test_client, "mouse_click")
assert(activated == "request::activate", "Click must activate client without focusing screen")
