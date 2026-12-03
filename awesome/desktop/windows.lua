local awful = require("awful")
local gears = require("gears")
local wibox = require("wibox")
local config = require("desktop.config")
local p = require("desktop.theme").palette
local icons = require("desktop.icons")
local ui = require("desktop.ui")
local M = {}
local history = setmetatable({}, { __mode = "k" })
local serial = 0
local switcher
local modifier_keys = {
    Mod1 = { Alt_L = true, Alt_R = true, Meta_L = true, Meta_R = true },
    Mod4 = { Super_L = true, Super_R = true, Hyper_L = true, Hyper_R = true },
    Control = { Control_L = true, Control_R = true },
    Shift = { Shift_L = true, Shift_R = true },
}


function M.activate(c, context)
    if not c or not c.valid then return end
    c.minimized = false
    if not c:isvisible() then
        local tags = c:tags()
        if tags[1] then tags[1]:view_only() end
    end
    c:emit_signal("request::activate", context or "desktop", { raise = true })
end

function M.snap(c, column, row)
    if not c then return end
    local g = c.screen.workarea
    local half_width, half_height = math.floor(g.width / 2), math.floor(g.height / 2)
    local x = g.x + (column == 2 and half_width or 0)
    local y = g.y + (row == 2 and half_height or 0)
    local width = column == 1 and half_width or column == 2 and g.width - half_width or g.width
    local height = row == 1 and half_height or row == 2 and g.height - half_height or g.height
    c.fullscreen, c.maximized, c.maximized_horizontal, c.maximized_vertical = false, false, false, false
    c.floating = true
    c:geometry({ x = x, y = y, width = math.max(1, width - 2 * c.border_width),
        height = math.max(1, height - 2 * c.border_width) })
end

function M.layout(s)
    local tag = s.selected_tag
    if tag then
        tag.layout = tag.layout == awful.layout.suit.floating and awful.layout.suit.tile or awful.layout.suit.floating
    end
end

local function snap_on_drop(c)
    if not c.floating and awful.layout.get(c.screen) ~= awful.layout.suit.floating then return end
    local g, cursor, edge = c.screen.geometry, mouse.coords(), config.windows.snap_edge
    if edge <= 0 then return end
    local col = cursor.x < g.x + edge and 1 or cursor.x >= g.x + g.width - edge and 2 or nil
    local row = cursor.y < g.y + config.panel.height + edge and 1
        or cursor.y >= g.y + g.height - edge and 2 or nil
    if col then M.snap(c, col, row)
    elseif row == 1 then c.maximized = true
    elseif row == 2 then M.snap(c, nil, row) end
end

-- Resize relative to the press point. Awesome's stock resize first warps the
-- pointer to a corner, which is particularly surprising on a titlebar.
local function drag(c, button, started)
    if c.maximized or c.fullscreen or mousegrabber.isrunning() then return end
    if button == 1 and not c.floating and awful.layout.get(c.screen) ~= awful.layout.suit.floating then
        awful.mouse.client.move(c)
        return
    end
    local start, g = mouse.coords(), c:geometry()
    local left = start.x < g.x + g.width / 2
    local upper = start.y < g.y + g.height / 2
    local moved = false
    mousegrabber.run(function(pointer)
        if not c.valid then return false end
        local dx, dy = pointer.x - start.x, pointer.y - start.y
        if not moved and math.max(math.abs(dx), math.abs(dy)) >= config.drag_threshold then
            moved = true
            if started then started() end
        end
        if moved then
            if button == 1 then
                c:geometry({ x = g.x + dx, y = g.y + dy })
                if not pointer.buttons[button] then snap_on_drop(c) end
            else
                if not c.floating and awful.layout.get(c.screen) ~= awful.layout.suit.floating then c.floating = true end
                local width = math.max(1, g.width + (left and -dx or dx))
                local height = math.max(config.windows.titlebar_height + 1, g.height + (upper and -dy or dy))
                c:geometry({ x = left and g.x + g.width - width or g.x,
                    y = upper and g.y + g.height - height or g.y, width = width, height = height })
            end
        end
        return pointer.buttons[button]
    end, button == 1 and "fleur" or "crosshair")
end

local function titlebar(c)
    local active = c == client.focus
    local title = ui.label(c.name or "", active and p.fg or p.muted)
    title.ellipsize = "end"
    local last_click
    local area = wibox.layout.align.horizontal()
    local emblem = ui.image(c.icon or icons.symbol("desktop", p.accent), 16)
    area:set_left(wibox.container.margin(ui.center(emblem), 11, 9, 0, 0))
    area:set_middle(title)
    area:buttons(gears.table.join(
        awful.button({}, 1, function()
            M.activate(c, "titlebar")
            local now = require("lgi").GLib.get_monotonic_time()
            if last_click and now - last_click < 300000 then
                c.maximized = not c.maximized
                last_click = nil
            else
                last_click = now
                drag(c, 1, function() last_click = nil end)
            end
        end),
        awful.button({}, 3, function() M.activate(c, "titlebar"); drag(c, 3) end)))
    local minimize = ui.button(ui.center(ui.icon("minimize", 16)), function() c.minimized = true end, { pad = 7 })
    local maximize_icon = ui.icon(c.maximized and "restore" or "maximize", 16)
    local maximize = ui.button(ui.center(maximize_icon), function() c.maximized = not c.maximized end, { pad = 7 })
    local close = ui.button(ui.center(ui.icon("close", 16, p.red)), function() c:kill() end, { pad = 7 })
    local function refresh()
        active = c == client.focus
        ui.text(title, c.name or "", active and p.fg or p.muted)
        emblem.image = c.icon or icons.symbol("desktop", p.accent)
        maximize_icon.image = icons.symbol(c.maximized and "restore" or "maximize", p.muted)
    end
    local container = wibox.layout.align.horizontal()
    container:set_middle(area)
    container:set_right(wibox.container.margin(ui.row(2, minimize, maximize, close), 4, 5, 4, 4))
    awful.titlebar(c, { size = config.windows.titlebar_height }):set_widget(container)
    for _, signal in ipairs({ "focus", "unfocus", "property::name", "property::icon", "property::maximized" }) do
        c:connect_signal(signal, refresh)
    end
    refresh()
end

function M.alt_tab(reverse)
    if switcher then return end
    local s = awful.screen.focused()
    local list = {}
    for _, c in ipairs(s.all_clients) do
        if not c.skip_taskbar and (c.type == "normal" or c.type == "dialog") then
            for _, t in ipairs(c:tags()) do
                if t.selected then list[#list + 1] = c; break end
            end
        end
    end
    table.sort(list, function(a, b) return (history[a] or 0) > (history[b] or 0) end)
    if #list < 2 then if list[1] then M.activate(list[1]) end; return end
    local selected = reverse and #list or 2
    local forward, backward = config.keys.switch, config.keys.switch_back
    local binding = reverse and backward or forward
    local release_keys
    for i = 2, #binding do
        local modifier = binding[i] == "mod" and config.modkey or binding[i]
        if modifier_keys[modifier] then release_keys = modifier_keys[modifier]; break end
    end
    if not release_keys then M.activate(list[selected], "desktop.switcher"); return end
    local width = math.min(380, s.geometry.width - 24)
    local offset = 1
    local count = math.min(#list, math.max(1, math.floor((s.geometry.height - 100) / 36)), 8)
    local box = wibox({ screen = s, width = width, height = 42 + count * 36,
        ontop = true, visible = true, input_passthrough = true, bg = p.surface, shape = ui.round(12),
        border_width = 1, border_color = p.line })
    awful.placement.centered(box, { parent = s })
    local function render()
        if selected < offset then offset = selected end
        if selected >= offset + count then offset = selected - count + 1 end
        local rows = ui.column(4, wibox.container.margin(ui.label("Switch windows", p.muted), 8, 0, 0, 4))
        for i = offset, offset + count - 1 do
            local c = list[i]
            local label = ui.label(c.valid and (c.name or c.class or "Window") or "Closed window")
            local icon = c.valid and c.icon or icons.symbol("desktop", p.accent)
            local entry = ui.row(10, ui.center(ui.image(icon, 19)), label)
            local row = wibox.container.background(wibox.container.margin(entry, 8, 8, 0, 0),
                i == selected and p.raised or nil, ui.round(7))
            row.forced_height = 32
            rows:add(row)
        end
        box.widget = wibox.container.margin(rows, 12, 12, 10, 10)
    end
    switcher = awful.keygrabber.run(function(modifiers, key, event)
        if key == "Escape" or (event == "release" and release_keys[key]) then
            awful.keygrabber.stop(switcher)
            switcher, box.visible = nil, false
            if key ~= "Escape" then M.activate(list[selected], "desktop.switcher") end
        elseif event == "press" and ((forward and key == forward[1]) or (backward and key == backward[1])
            or key == "ISO_Left_Tab") then
            local backwards = key == "ISO_Left_Tab" or gears.table.hasitem(modifiers, "Shift")
                or (backward and key == backward[1] and (not forward or key ~= forward[1]))
            selected = (selected - 1 + (backwards and -1 or 1)) % #list + 1
            render()
        end
    end)
    render()
end

function M.start(keys)
    awful.layout.layouts = { awful.layout.suit.floating, awful.layout.suit.tile }
    awful.rules.rules = {
        { rule = {}, properties = {
            border_width = config.windows.border_width, border_color = p.line, focus = awful.client.focus.filter,
            raise = true, keys = keys, screen = awful.screen.preferred,
            placement = awful.placement.no_overlap + awful.placement.no_offscreen,
            size_hints_honor = false,
            buttons = gears.table.join(
                awful.button({}, 1, function(c) M.activate(c, "mouse_click") end),
                awful.button({ config.modkey }, 1, function(c) M.activate(c); drag(c, 1) end),
                awful.button({ config.modkey }, 3, function(c) M.activate(c); drag(c, 3) end)),
        } },
        { rule_any = { type = { "normal", "dialog" } }, properties = { titlebars_enabled = true } },
        { rule_any = { type = { "dialog", "utility" } }, properties = { floating = true } },
    }
    client.connect_signal("request::titlebars", titlebar)
    client.connect_signal("focus", function(c) serial = serial + 1; history[c] = serial; c.border_color = p.accent end)
    client.connect_signal("unfocus", function(c) c.border_color = p.line end)
    client.connect_signal("mouse::enter", function(c)
        if config.windows.focus_follows_mouse then
            c:emit_signal("request::activate", "mouse_enter", { raise = false })
        end
    end)
end

return M
