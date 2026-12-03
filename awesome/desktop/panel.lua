local awful = require("awful")
local gears = require("gears")
local wibox = require("wibox")
local config = require("desktop.config")
local windows = require("desktop.windows")
local p = require("desktop.theme").palette
local ui = require("desktop.ui")
local M = {}

local function workspace(s)
    local row = ui.row(4)
    local function update()
        row:reset()
        for _, t in ipairs(s.tags) do
            local active = t.selected
            local count = #t:clients()
            local label = ui.label(t.name, active and p.accent or count > 0 and p.fg or p.dim)
            local button = ui.button(ui.center(label), function() t:view_only() end,
                { bg = active and p.raised or nil, pad = 0, height = 24 })
            button.forced_width = 25
            row:add(button)
        end
    end
    for _, signal in ipairs({ "property::selected", "property::name", "tagged", "untagged" }) do
        awful.tag.attached_connect_signal(s, signal, update)
    end
    update()
    return ui.center(row)
end

local function clock(s, on_calendar)
    local time = ui.label("", p.fg)
    local date = ui.label("", p.muted)
    local function update()
        time.text = os.date(config.panel.clock_format)
        ui.text(date, os.date(config.panel.date_format), p.muted)
    end
    local widget = ui.button(ui.row(9, time, date), function() on_calendar(s) end, { height = 26 })
    local timer = gears.timer({ timeout = 1, call_now = true, autostart = true, callback = update })
    return ui.center(widget), timer
end

function M.attach(s, actions, indicators)
    local main = awful.wibar({ position = "top", screen = s, height = config.panel.height, bg = p.panel })
    local menu = ui.button(ui.row(7, ui.center(ui.icon("grid", 16, p.accent)), ui.label("Applications")),
        function() actions.launcher(s) end, { height = 26 })
    local layout = ui.button(ui.center(ui.icon("layout", 15)), function() windows.layout(s) end, { height = 24 })
    ui.tooltip(layout, "Switch floating and tiled layouts")
    local left = wibox.container.margin(ui.row(9, ui.center(menu), workspace(s), ui.center(layout)), 8, 0, 0, 0)
    local center, timer = clock(s, actions.calendar)
    local right = wibox.container.margin(indicators and indicators(s) or ui.row(0), 0, 10, 0, 0)
    local contents = wibox.layout.align.horizontal()
    contents.expand = "outside"
    contents:set_left(left)
    contents:set_middle(center)
    contents:set_right(wibox.container.place(right, "right", "center"))
    local body = wibox.layout.align.vertical()
    body:set_middle(contents)
    body:set_bottom(ui.rule())
    main.widget = body
    s.desktop_panel = { bar = main, timer = timer }
end

function M.start()
    os.setlocale(config.panel.date_locale, "time")
    screen.connect_signal("removed", function(s)
        if s.desktop_panel then s.desktop_panel.timer:stop() end
    end)
end

return M
