local awful = require("awful")
local apps = require("desktop.apps")
local gears = require("gears")
local wibox = require("wibox")
local config = require("desktop.config")
local p = require("desktop.theme").palette
local ui = require("desktop.ui")
local state = require("desktop.state")
local M = {}
local preferences = {}
local active, automatic, box

local function identity(c)
    if not c then return nil end
    return (c.class or c.instance or tostring(c.window)):lower()
end

function M.group()
    return awesome.xkb_get_layout_group() or 0
end

function M.label()
    return config.keyboard.labels[M.group() + 1] or "?"
end

local function preference_key(identity_key)
    return "xkb-" .. identity_key:gsub(".", function(char) return ("%02x"):format(char:byte()) end)
end

local function display()
    local s = mouse.screen or awful.screen.focused()
    if not box then
        box = wibox({ width = 98, height = 40, ontop = true, input_passthrough = true,
            bg = p.surface, border_width = 1, border_color = p.line, shape = ui.round(10) })
    end
    box.screen = s
    box.widget = ui.center(ui.row(8, ui.center(ui.icon("keyboard", 18, p.accent)), ui.label(M.label())))
    local g = s.geometry
    box.x, box.y = g.x + math.floor((g.width - box.width) / 2), g.y + config.panel.height + 24
    box.visible = true
    M.timer:again()
end

function M.select(group)
    if group ~= M.group() then awesome.xkb_set_layout_group(group) end
end

function M.next()
    M.select((M.group() + 1) % #config.keyboard.layouts)
end

function M.start()
    M.timer = gears.timer({ timeout = config.keyboard.osd_seconds, single_shot = true,
        callback = function() if box then box.visible = false end end })
    local function restore(c)
        active = identity(c)
        if not active then return end
        local target = preferences[active]
        if target == nil then
            target = tonumber(state.get(preference_key(active))) or 0
            if target < 0 or target >= #config.keyboard.layouts then target = 0 end
            preferences[active] = target
        end
        if target ~= M.group() then
            automatic = target
            M.select(target)
        end
    end
    client.connect_signal("focus", restore)
    client.connect_signal("property::class", function(c) if c == client.focus then restore(c) end end)
    client.connect_signal("unfocus", function(c) if active == identity(c) then active = nil end end)
    awesome.connect_signal("xkb::group_changed", function()
        local group = M.group()
        local restored = automatic == group
        automatic = nil
        if not restored then
            if active then
                preferences[active] = group
                state.set(preference_key(active), tostring(group))
            end
            display()
        end
        awesome.emit_signal("desktop::keyboard")
    end)
    apps.run({ "setxkbmap", "-layout", table.concat(config.keyboard.layouts, ","),
        "-option", "", "-option", config.keyboard.toggle }, function(_, err, code)
        if code == 0 then restore(client.focus)
        else apps.notice("Keyboard setup failed", err) end
    end)
end

return M
