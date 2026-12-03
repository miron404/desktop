local awful = require("awful")
local gears = require("gears")
local lgi = require("lgi")
local config = require("desktop.config")
local apps = require("desktop.apps")
local M = { data = {} }
local Gio, GLib = lgi.Gio, lgi.GLib
local pending = {}
local previous
local emit = function() awesome.emit_signal("desktop::stats", M.data) end

local function command(argv, callback)
    local cmd = { "env", "LC_ALL=C" }
    for _, arg in ipairs(argv) do cmd[#cmd + 1] = arg end
    apps.run(cmd, callback)
end

local function action(argv, refresh)
    command(argv, function(_, err, code)
        if code ~= 0 then apps.notice("System control failed", gears.string.xml_escape(err)) end
        if refresh then refresh() end
    end)
end

local function sample()
    if pending.sample then return end
    pending.sample = true
    apps.run({ "python3", config.root .. "/helpers/sample.py", config.stats.network_interface or "" }, function(stdout)
        pending.sample = false
        local data = {}
        for name, value in stdout:gmatch("([^\t\n]+)\t([^\n]+)") do data[name] = tonumber(value) or value end
        local stats = M.data
        local now = GLib.get_monotonic_time() / 1000000
        if previous then
            if data.cpu_total and previous.cpu_total and data.cpu_total > previous.cpu_total then
                local total = data.cpu_total - previous.cpu_total
                stats.cpu = math.max(0, math.min(100,
                    math.floor(100 * (total - data.cpu_idle + previous.cpu_idle) / total + 0.5)))
            else
                stats.cpu = nil
            end
            for key, field in pairs({ rx = "rx_bytes", tx = "tx_bytes" }) do
                stats[key] = data.interface == previous.interface and data[field] and previous[field]
                    and math.max(0, (data[field] - previous[field]) / (now - previous.time)) or nil
            end
        end
        data.time = now
        previous = data
        stats.ram = data.mem_available and data.mem_total and data.mem_total > 0
            and math.floor(100 * (data.mem_total - data.mem_available) / data.mem_total + 0.5) or nil
        for _, field in ipairs({ "temperature", "battery", "battery_status", "interface" }) do stats[field] = data[field] end
        emit()
    end)
end

local function audio()
    if pending.audio then return end
    pending.audio = true
    local function done(volume, muted, backend)
        pending.audio = false
        M.data.volume, M.data.muted, M.data.audio = volume, muted, backend
        emit()
    end
    local function pulse()
        if not apps.available({ "pactl" }) then done(); return end
        command({ "pactl", "get-sink-volume", "@DEFAULT_SINK@" }, function(stdout, _, code)
            if code ~= 0 then done(); return end
            local value = tonumber(stdout:match("(%d+)%%"))
            command({ "pactl", "get-sink-mute", "@DEFAULT_SINK@" }, function(out)
                done(value, out:match("yes") ~= nil, "pactl")
            end)
        end)
    end
    if apps.available({ "wpctl" }) then
        command({ "wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@" }, function(stdout, _, code)
            local value = code == 0 and tonumber(stdout:match("Volume:%s*([%d.]+)"))
            if value then done(math.floor(value * 100 + 0.5), stdout:find("MUTED", 1, true) ~= nil, "wpctl")
            else pulse() end
        end)
    else pulse() end
end

function M.volume(delta)
    local data = M.data
    if config.fixture then
        if not data.volume then return end
        if delta then data.volume = math.max(0, math.min(100, data.volume + delta))
        else data.muted = not data.muted end
        emit()
    elseif data.audio == "wpctl" then
        action(delta and { "wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@",
            ("%d%%%s"):format(math.abs(delta), delta < 0 and "-" or "+") }
            or { "wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle" }, audio)
    elseif data.audio == "pactl" then
        action(delta and { "pactl", "set-sink-volume", "@DEFAULT_SINK@",
            math.max(0, math.min(100, (data.volume or 0) + delta)) .. "%" }
            or { "pactl", "set-sink-mute", "@DEFAULT_SINK@", "toggle" }, audio)
    end
end

local function columns(line)
    local parts, field, escaped = {}, {}, false
    for char in line:gmatch(".") do
        if escaped then field[#field + 1] = char; escaped = false
        elseif char == "\\" then escaped = true
        elseif char == ":" then parts[#parts + 1] = table.concat(field); field = {}
        else field[#field + 1] = char end
    end
    parts[#parts + 1] = table.concat(field)
    return parts
end

local function wifi_list(rescan, handler)
    if not apps.available({ "nmcli" }) then handler({}, false); return end
    command({ "nmcli", "-w", "8", "-t", "-f", "ACTIVE,SSID,SIGNAL,SECURITY", "device", "wifi", "list",
        "--rescan", rescan and "yes" or "no" }, function(stdout, _, code)
        local networks, seen = {}, {}
        for line in stdout:gmatch("[^\n]+") do
            local row = columns(line)
            local ssid = row[2]
            if ssid and ssid ~= "" and (not seen[ssid] or row[1] == "yes") then
                local item = { name = ssid, active = row[1] == "yes", strength = tonumber(row[3]),
                    secure = row[4] and row[4] ~= "" and row[4] ~= "--" }
                seen[ssid] = item
            end
        end
        for _, item in pairs(seen) do networks[#networks + 1] = item end
        table.sort(networks, function(a, b)
            if a.active ~= b.active then return a.active end
            return (a.strength or 0) > (b.strength or 0)
        end)
        handler(networks, code == 0)
    end)
end

local function wifi()
    if pending.wifi or not apps.available({ "nmcli" }) then return end
    pending.wifi = true
    command({ "nmcli", "-t", "-f", "WIFI", "radio" }, function(out, _, code)
        M.data.wifi_enabled = code == 0 and out:match("enabled") ~= nil
        wifi_list(false, function(items, available)
            pending.wifi = false
            local first = items[1]
            M.data.wifi_available = code == 0
            M.data.wifi = available and first and first.active or false
            M.data.ssid = M.data.wifi and first.name or nil
            M.data.strength = M.data.wifi and first.strength or nil
            emit()
        end)
    end)
end

function M.networks(handler)
    if config.fixture then
        local items = {}
        if M.data.wifi_enabled then
            for i, name in ipairs(config.fixture_data.networks or {}) do
                items[#items + 1] = { name = name, active = M.data.ssid == name, strength = 81 - (i - 1) * 14 }
            end
        end
        handler(items, true)
    else
        wifi_list(true, handler)
    end
end

function M.radio()
    if config.fixture then
        M.data.wifi_enabled = not M.data.wifi_enabled
        M.data.wifi = M.data.wifi_enabled and M.data.ssid ~= nil
        emit()
    else
        action({ "nmcli", "radio", "wifi", M.data.wifi_enabled and "off" or "on" }, wifi)
    end
end

function M.connect(network)
    if config.fixture then
        M.data.ssid, M.data.strength, M.data.wifi = network.name, network.strength, true
        emit()
    elseif network.secure then
        local cmd = { table.unpack(config.terminal_exec) }
        for _, arg in ipairs({ "nmcli", "--ask", "device", "wifi", "connect", network.name }) do
            cmd[#cmd + 1] = arg
        end
        apps.spawn(cmd)
    else
        action({ "nmcli", "-w", "12", "device", "wifi", "connect", network.name }, wifi)
    end
end

local function profiles()
    if pending.profiles or not apps.available({ "powerprofilesctl" }) then return end
    pending.profiles = true
    command({ "powerprofilesctl", "list" }, function(out)
        pending.profiles = false
        local available = {}
        M.data.profile = nil
        for line in out:gmatch("[^\n]+") do
            local mark, profile = line:match("^%s*(%*?)%s*([%l%-]+):%s*$")
            if profile then
                available[profile] = true
                if mark == "*" then M.data.profile = profile end
            end
        end
        M.data.profiles = available
        emit()
    end)
end

function M.profile(name)
    if config.fixture then M.data.profile = name; emit()
    else action({ "powerprofilesctl", "set", name }, profiles) end
end

function M.start()
    if config.fixture then
        M.data = gears.table.clone(config.fixture_data, true)
        M.data.interface, M.data.wifi_available, M.data.wifi_enabled = "fixture0", true, true
        M.data.profiles = { performance = true, balanced = true, ["power-saver"] = true }
        emit()
        return
    end
    local refresh_audio = gears.timer({ timeout = 0.2, single_shot = true, callback = audio })
    local pulse_events
    local function subscribe()
        if pulse_events or not apps.available({ "pactl" }) then return end
        pulse_events = awful.spawn.with_line_callback({ "pactl", "subscribe" }, {
            stdout = function(line)
                if line:match("sink") or line:match("server") then refresh_audio:again() end
            end,
            exit = function() pulse_events = nil end,
        })
        if type(pulse_events) ~= "number" then pulse_events = nil end
    end
    local function watch_services(_, result)
        local ok, connection = pcall(Gio.bus_get_finish, result)
        if not ok or not connection then return end
        local refresh_wifi = gears.timer({ timeout = 0.4, single_shot = true, callback = wifi })
        local refresh_power = gears.timer({ timeout = 0.4, single_shot = true, callback = profiles })
        connection:signal_subscribe("org.freedesktop.NetworkManager", "org.freedesktop.DBus.Properties",
            "PropertiesChanged", nil, nil, "NONE", function() refresh_wifi:again() end)
        for _, service in ipairs({ "org.freedesktop.UPower.PowerProfiles", "net.hadess.PowerProfiles" }) do
            connection:signal_subscribe(service, "org.freedesktop.DBus.Properties", "PropertiesChanged",
                nil, nil, "NONE", function() refresh_power:again() end)
        end
        M.bus = connection
    end
    Gio.bus_get("SYSTEM", nil, watch_services)
    gears.timer({ timeout = config.stats.interval, autostart = true, call_now = true, callback = sample })
    gears.timer({ timeout = 6, autostart = true, call_now = true, callback = function()
        if not pulse_events then audio(); subscribe() end
    end })
    gears.timer({ timeout = 25, autostart = true, call_now = true, callback = function() wifi(); profiles() end })
end

return M
