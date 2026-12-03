local awful = require("awful")
local gears = require("gears")
local wibox = require("wibox")
local config = require("desktop.config")
local apps = require("desktop.apps")
local state = require("desktop.state")
local icons = require("desktop.icons")
local p = require("desktop.theme").palette
local ui = require("desktop.ui")
local popup = require("desktop.popup")
local windows = require("desktop.windows")
local M = {}
local views = {}
local settings = config.dock
local pins = {}
local identities = setmetatable({}, { __mode = "k" })
local invalidate = {}

for _, pin in ipairs(settings.pinned) do pins[#pins + 1] = pin.id end
local saved = state.get("dock-pins")
if saved then
    pins = {}
    for id in saved:gmatch("[^\n]+") do pins[#pins + 1] = id end
end

local function set_pinned(id, pinned)
    local index = gears.table.hasitem(pins, id)
    if pinned and not index then pins[#pins + 1] = id end
    if not pinned and index then table.remove(pins, index) end
    state.set("dock-pins", table.concat(pins, "\n"))
    M.refresh()
end

local function description(id, clients)
    for _, pin in ipairs(settings.pinned) do
        if pin.id == id then
            local icon = icons.system(pin.icon, settings.icon_size) or icons.system(pin.fallback, settings.icon_size)
            return pin.name, icon or (pin.symbol and icons.symbol(pin.symbol, p.accent)),
                function() apps.spawn(pin.command) end
        end
    end
    local desktop_id = id:match("^app:(.+)")
    local app = desktop_id and apps.find(desktop_id)
    if app then
        return app:get_display_name(), icons.system(app:get_icon(), settings.icon_size),
            function() apps.launch(app) end
    end
    local c = clients[1]
    return c and (c.class or c.name) or id, c and c.icon
end

local function tile(s, id, clients)
    local name, icon, launch = description(id, clients)
    local pinned = gears.table.hasitem(pins, id)
    local focused = gears.table.hasitem(clients, client.focus)
    local width = settings.icon_size + 14
    local mark = wibox.widget.base.make_widget(nil, nil, { enable_properties = true })
    mark.forced_width = focused and 15 or 5
    mark.forced_height = 3
    function mark.draw(_, _, cr, w, h)
        if #clients == 0 then return end
        local r, g, b = gears.color.parse_color(focused and p.accent or p.dim)
        cr:set_source_rgb(r, g, b)
        ui.round(2)(cr, w, h)
        cr:fill()
    end
    local image = ui.image(icon or icons.system("application-x-executable", settings.icon_size)
        or icons.symbol("desktop", p.accent), settings.icon_size)
    local content = ui.column(4, ui.center(image), ui.center(mark))
    local function activate()
        if #clients == 0 then if launch then launch() end; return end
        if #clients == 1 and focused then clients[1].minimized = true; return end
        windows.activate(clients[(focused or 0) % #clients + 1], "desktop.dock")
    end
    local function menu()
        local list = ui.column(3, popup.heading(name, #clients > 0 and ("%d open window(s)"):format(#clients) or nil),
            ui.rule())
        local rows = 0
        local function add(title, action, symbol)
            list:add(popup.item(title, action, symbol and ui.icon(symbol, 15)))
            rows = rows + 1
        end
        if launch then
            add("Open new window", launch, "plus")
            add(pinned and "Unpin from dock" or "Pin to dock", function() set_pinned(id, not pinned) end, "grid")
        end
        for i = 1, math.min(#clients, 6) do
            local c = clients[i]
            add(c.name or "Window", function() windows.activate(c) end, "desktop")
        end
        if #clients > 0 then
            add("Close all windows", function()
                for _, c in ipairs(clients) do if c.valid then c:kill() end end
            end, "close")
        end
        popup.open("dock-" .. id, s, "bottom", list, 260, (#clients > 0 and 65 or 46) + rows * 33)
    end
    local box = ui.button(ui.center(content), nil,
        { pad = 0, bg = focused and p.surface or nil, radius = 9 })
    box.forced_width = width
    box:buttons(gears.table.join(awful.button({}, 1, activate), awful.button({}, 3, menu),
        awful.button({}, 2, function() if launch then launch() end end)))
    ui.tooltip(box, name)
    return box
end

local function rebuild(s, view)
    local grouped, order = {}, {}
    for _, id in ipairs(pins) do grouped[id] = {}; order[#order + 1] = id end
    for _, c in ipairs(s:get_all_clients(false)) do
        if not c.skip_taskbar and (c.type == "normal" or c.type == "dialog") then
            local id = identities[c]
            if not id then id = apps.identify(c); identities[c] = id end
            if not grouped[id] then grouped[id] = {}; order[#order + 1] = id end
            grouped[id][#grouped[id] + 1] = c
        end
    end
    view.row:reset()
    local capacity = math.max(1, math.min(settings.max_items,
        math.floor((s.geometry.width - 18 + settings.spacing) / (settings.icon_size + 14 + settings.spacing))))
    if #order > capacity then capacity = capacity - 1 end
    for i = 1, math.min(#order, capacity) do
        local id = order[i]
        view.row:add(tile(s, id, grouped[id]))
    end
    if #order > capacity then
        local button = ui.button(ui.center(ui.icon("grid", 20, p.accent)), function()
            local list = ui.column(3, popup.heading("More applications"), ui.rule())
            local count = math.min(math.floor((s.geometry.height - config.dock.height - 60) / 33), #order - capacity)
            for i = capacity + 1, capacity + count do
                local id = order[i]
                local name, _, launch = description(id, grouped[id])
                list:add(popup.item(name, function()
                    if grouped[id][1] then windows.activate(grouped[id][1]) elseif launch then launch() end
                end))
            end
            popup.open("dock-overflow", s, "bottom", list, 250, 47 + count * 33)
        end, { pad = 10 })
        view.row:add(button)
    end
end

function M.refresh()
    if invalidate.pending then return end
    invalidate.pending = true
    gears.timer.delayed_call(function()
        invalidate.pending = false
        for s, view in pairs(views) do if s.valid then rebuild(s, view) end end
    end)
end

function M.attach(s)
    local row = ui.row(settings.spacing)
    local box = wibox({ screen = s, ontop = true, type = "dock", bg = p.panel, visible = true })
    local body = wibox.layout.align.vertical()
    body:set_top(ui.rule())
    body:set_middle(wibox.container.margin(ui.center(row), 0, 0, 3, 3))
    box.widget = body
    local view = { box = box, row = row, progress = 1, wanted = true }
    views[s] = view

    local function place()
        local g = s.geometry
        box:geometry({ x = g.x, y = g.y + g.height - math.floor(settings.height * view.progress + 0.5),
            width = g.width, height = settings.height })
        box.visible = view.progress > 0
        box:struts({ bottom = settings.autohide and 0 or settings.height })
    end

    local animator = gears.timer({ timeout = 1 / 60, callback = function(timer)
        local step = (1 / 60) / math.max(0.01, config.animation.seconds)
        view.progress = view.wanted and math.min(1, view.progress + step) or math.max(0, view.progress - step)
        place()
        if view.progress == 0 or view.progress == 1 then timer:stop() end
    end })
    local function show(wanted)
        if wanted == view.wanted then return end
        view.wanted = wanted
        if config.animation.enabled then
            if not animator.started then animator:start() end
        else
            view.progress = wanted and 1 or 0
            place()
        end
    end

    local hide = gears.timer({ timeout = settings.hide_delay, single_shot = true, callback = function() show(false) end })
    local edge = gears.timer({ timeout = settings.edge_interval, autostart = settings.autohide, callback = function()
        local g, cursor = s.geometry, mouse.coords()
        local bottom = g.y + g.height
        local over = cursor.x >= g.x and cursor.x < g.x + g.width and cursor.y < bottom
            and cursor.y >= bottom - (view.wanted and settings.height or settings.reveal_pixels)
        if over or popup.for_screen(s, "bottom") then
            if hide.started then hide:stop() end
            show(true)
        elseif view.wanted and not hide.started then
            hide:start()
        end
    end })
    s:connect_signal("property::geometry", function() place(); M.refresh() end)
    view.dispose = function()
        for _, timer in ipairs({ animator, hide, edge }) do if timer.started then timer:stop() end end
        box.visible = false
    end
    place()
    M.refresh()
end

function M.start()
    for _, signal in ipairs({ "manage", "unmanage", "focus", "unfocus", "property::minimized",
        "property::screen", "property::name", "property::icon", "property::skip_taskbar" }) do
        client.connect_signal(signal, M.refresh)
    end
    for _, prop in ipairs({ "class", "instance" }) do
        client.connect_signal("property::" .. prop, function(c) identities[c] = nil; M.refresh() end)
    end
    screen.connect_signal("removed", function(s)
        if views[s] then views[s].dispose(); views[s] = nil end
    end)
end

return M
