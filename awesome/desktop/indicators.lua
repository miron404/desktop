local awful = require("awful")
local gears = require("gears")
local wibox = require("wibox")
local config = require("desktop.config")
local p = require("desktop.theme").palette
local apps = require("desktop.apps")
local icons = require("desktop.icons")
local keyboard = require("desktop.keyboard")
local popup = require("desktop.popup")
local stats = require("desktop.stats")
local ui = require("desktop.ui")
local M = {}

local profile_info = {
    performance = { "Performance", p.red },
    balanced = { "Balanced", p.green },
    ["power-saver"] = { "Power saver", p.yellow },
}

local function percent(value)
    return value and ("%d%%"):format(value) or "—"
end

local function speed(value)
    if not value then return "—" end
    if value >= 1048576 then return ("%.1f MiB/s"):format(value / 1048576) end
    return ("%.0f KiB/s"):format(value / 1024)
end

local function profile_dot(color)
    local dot = wibox.widget.base.make_widget(nil, nil, { enable_properties = true })
    dot.forced_width, dot.forced_height = 6, 6
    dot.color = color
    function dot:draw(_, cr, w, h)
        gears.shape.circle(cr, w, h)
        cr:set_source(gears.color(self.color))
        cr:fill()
    end
    return dot
end

local function information(s)
    local data = stats.data
    local list = ui.column(6, popup.heading("System monitor", data.interface or "System resources"), ui.rule(),
        popup.item("CPU usage", nil, ui.icon("cpu", 16), ui.label(percent(data.cpu))),
        popup.item("CPU temperature", nil, ui.icon("temp", 16),
            ui.label(data.temperature and ("%d °C"):format(data.temperature) or "Unavailable")),
        popup.item("Memory used", nil, ui.icon("ram", 16), ui.label(percent(data.ram))),
        popup.item("Download", nil, ui.icon("network", 16), ui.label(speed(data.rx))),
        popup.item("Upload", nil, ui.icon("network", 16), ui.label(speed(data.tx))),
        ui.rule(), popup.item("Open process monitor", function() apps.spawn(config.task_manager) end, ui.icon("terminal", 16)))
    popup.open("stats", s, "top", list, 302, 287)
end

local function wifi(s)
    local data = stats.data
    local heading = popup.heading("Wi-Fi", data.ssid or (data.wifi_available and "Disconnected" or "NetworkManager unavailable"))
    local list = ui.column(4, heading, ui.rule())
    local networks = ui.column(3)
    if data.wifi_available then
        list:add(popup.item(data.wifi_enabled and "Turn Wi-Fi off" or "Turn Wi-Fi on", stats.radio, ui.icon("power", 16)))
    end
    list:add(networks)
    list:add(popup.item("Network connections", apps.available(config.network_settings) and function()
        apps.spawn(config.network_settings)
    end or nil, ui.icon("network", 16)))
    local key = "wifi-" .. s.index
    local max_rows = math.max(0, math.min(config.stats.wifi_rows, math.floor((s.geometry.height - 200) / 33)))
    popup.open(key, s, "top", list, 288, data.wifi_available and (139 + max_rows * 33) or 96)
    if data.wifi_enabled and popup.is_open(key) then
        networks:add(popup.item("Scanning networks…"))
        stats.networks(function(items, ok)
            networks:reset()
            if #items == 0 then networks:add(popup.item(ok and "No networks found" or "Scan unavailable")) end
            for i = 1, math.min(#items, max_rows) do
                local network = items[i]
                networks:add(popup.item(network.name, function()
                    if not network.active then stats.connect(network) end
                end, ui.icon("wifi", 16, network.active and p.accent or p.muted),
                    network.active and ui.icon("check", 15, p.accent)
                        or network.strength and ui.label(percent(network.strength), p.muted)))
            end
        end)
    end
end

local function sound(s)
    local data = stats.data
    local value = ui.label("", p.fg)
    local bar = wibox.widget.progressbar()
    bar.max_value, bar.color, bar.background_color = 100, p.accent, p.raised
    bar.shape, bar.bar_shape, bar.forced_height = ui.round(3), ui.round(3), 6
    local function refresh()
        ui.text(value, stats.data.muted and "Muted" or percent(stats.data.volume))
        bar.value = math.min(100, stats.data.volume or 0)
    end
    refresh()
    local function change(delta)
        return function() stats.volume(delta); refresh() end
    end
    local controls = wibox.layout.align.horizontal()
    controls:set_left(ui.button(ui.center(ui.label("−")), change(-5), { bg = p.raised, height = 28 }))
    controls:set_middle(ui.center(ui.button(value, change(nil), { height = 28 })))
    controls:set_right(ui.button(ui.center(ui.label("+")), change(5), { bg = p.raised, height = 28 }))
    local list = ui.column(9, popup.heading("Sound", data.volume and "Output volume" or "Audio service unavailable"), ui.rule())
    if data.volume then list:add(bar); list:add(controls) end
    list:add(popup.item("Sound settings", apps.available(config.sound_settings) and function()
        apps.spawn(config.sound_settings)
    end or nil, ui.icon("speaker", 16)))
    local key = "sound-" .. s.index
    popup.open(key, s, "top", list, 265, data.volume and 166 or 108)
    if popup.is_open(key) then
        local function update()
            if popup.is_open(key) then refresh() else awesome.disconnect_signal("desktop::stats", update) end
        end
        awesome.connect_signal("desktop::stats", update)
    end
end

local function layouts(s)
    local list = ui.column(4, popup.heading("Keyboard", "Layout is remembered per application"), ui.rule())
    for i, label in ipairs(config.keyboard.labels) do
        list:add(popup.item(label, function() keyboard.select(i - 1) end, ui.icon("keyboard", 16),
            keyboard.group() == i - 1 and ui.icon("check", 15, p.accent)))
    end
    popup.open("keyboard-" .. s.index, s, "top", list, 286, 73 + #config.keyboard.labels * 34)
end

local function power(s)
    local data = stats.data
    local detail = data.battery and (percent(data.battery) .. "  ·  " .. (data.battery_status or "Battery"))
        or "Battery unavailable"
    local list = ui.column(4, popup.heading("Power", detail), ui.rule())
    local count = 0
    for _, id in ipairs({ "performance", "balanced", "power-saver" }) do
        local info = profile_info[id]
        if data.profiles and data.profiles[id] then
            list:add(popup.item(info[1], function() stats.profile(id) end, profile_dot(info[2]),
                id == data.profile and ui.icon("check", 15, p.accent) or nil))
            count = count + 1
        end
    end
    if count == 0 then list:add(popup.item("Power profiles unavailable")); count = 1 end
    popup.open("power-" .. s.index, s, "top", list, 245, 72 + count * 34)
end

function M.attach(s)
    local function button(inner, callback, pad)
        return ui.center(ui.button(inner, function() callback(s) end, { height = 26, pad = pad or 6 }))
    end
    local cpu, temp, ram, net = ui.label(""), ui.label(""), ui.label(""), ui.label("")
    local resources = ui.row(12, ui.row(5, ui.center(ui.icon("cpu", 15, p.accent)), cpu),
        ui.row(5, ui.center(ui.icon("temp", 15, p.yellow)), temp),
        ui.row(5, ui.center(ui.icon("ram", 15, p.cyan)), ram),
        ui.row(5, ui.center(ui.icon("network", 14, p.green)), net))
    local separator = wibox.container.background()
    separator.bg, separator.forced_width, separator.forced_height = p.line, 1, 17
    local wireless, speaker = ui.icon("offline", 18), ui.icon("mute", 18)
    local lang, charge = ui.label(""), ui.label("")
    local battery_icon = ui.image(icons.battery(nil, false, p.dim), 19)
    local battery = ui.row(4, ui.center(battery_icon), charge)
    local dot = profile_dot(p.dim)
    local volume = ui.button(ui.center(speaker), nil, { height = 26, pad = 6 })
    volume:buttons(gears.table.join(awful.button({}, 1, function() sound(s) end),
        awful.button({}, 2, function() stats.volume() end),
        awful.button({}, 4, function() stats.volume(5) end), awful.button({}, 5, function() stats.volume(-5) end)))
    local row = ui.row(6, button(resources, information), ui.center(separator),
        button(ui.center(wireless), wifi), ui.center(volume), button(ui.row(4, ui.center(ui.icon("keyboard", 15)), lang), layouts),
        button(ui.row(7, battery, ui.center(dot)), power, 5))
    local function update(data)
        ui.text(cpu, percent(data.cpu))
        ui.text(temp, data.temperature and ("%d°C"):format(data.temperature) or "—")
        ui.text(ram, percent(data.ram))
        ui.text(net, speed(data.rx) .. " / " .. speed(data.tx))
        local name = data.wifi and ((data.strength or 0) < 55 and "wifi_weak" or "wifi") or "offline"
        wireless.image = icons.symbol(name, data.wifi and p.fg or p.dim)
        speaker.image = icons.symbol((data.muted or not data.volume) and "mute" or "speaker", p.fg)
        battery.visible = type(data.battery) == "number"
        ui.text(charge, percent(data.battery))
        local color = data.battery and data.battery <= 20 and p.red or p.fg
        battery_icon.image = icons.battery(data.battery, data.battery_status == "Charging", color)
        dot.color = profile_info[data.profile] and profile_info[data.profile][2] or p.dim
        dot:emit_signal("widget::redraw_needed")
    end
    local function language() ui.text(lang, keyboard.label()) end
    awesome.connect_signal("desktop::stats", update)
    awesome.connect_signal("desktop::keyboard", language)
    s:connect_signal("removed", function()
        awesome.disconnect_signal("desktop::stats", update)
        awesome.disconnect_signal("desktop::keyboard", language)
    end)
    update(stats.data)
    language()
    return row
end

return M
