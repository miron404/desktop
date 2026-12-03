local awful = require("awful")
local lgi = require("lgi")
local naughty = require("naughty")
local config = require("desktop.config")
local Gio, GLib = lgi.Gio, lgi.GLib
local M = {}
local catalog

function M.path(path)
    return (path:gsub("^~/", GLib.get_home_dir() .. "/"):gsub("^~$", GLib.get_home_dir()))
end

function M.notice(title, detail)
    naughty.notify({ title = title, text = detail, timeout = 4 })
end

function M.available(command)
    return command and command[1] and GLib.find_program_in_path(command[1]) ~= nil
end

function M.spawn(command)
    if not M.available(command) then
        M.notice("Application unavailable", command and command[1] or "")
        return
    end
    local argv = {}
    for i, value in ipairs(command) do argv[i] = M.path(value) end
    local result = awful.spawn(argv, false)
    if type(result) == "string" then M.notice("Launch failed", result) end
end

function M.run(command, callback)
    if not M.available(command) then
        if callback then callback("", command[1] .. " is unavailable", 127) end
        return
    end
    local result = awful.spawn.easy_async(command, function(out, err, _, code)
        if callback then callback(out, err, code) end
    end)
    if type(result) == "string" and callback then callback("", result, 126) end
end

function M.open(path)
    local argv = { table.unpack(config.files) }
    argv[#argv + 1] = path
    M.spawn(argv)
end

function M.list()
    if not catalog then
        catalog = {}
        for _, app in ipairs(Gio.AppInfo.get_all()) do
            if app:should_show() then catalog[#catalog + 1] = app end
        end
        table.sort(catalog, function(a, b) return a:get_display_name():lower() < b:get_display_name():lower() end)
    end
    return catalog
end

local monitor = Gio.AppInfoMonitor.get()
monitor.on_changed = function() catalog = nil end

function M.find(id)
    return Gio.DesktopAppInfo.new(id)
end

function M.launch(app)
    if not app then return end
    local ok, launched, err = pcall(app.launch, app, {}, nil)
    if not ok or not launched then M.notice("Launch failed", tostring(err or launched)) end
end

function M.identify(c)
    local class = (c.class or ""):lower()
    for _, pin in ipairs(config.dock.pinned) do
        for _, name in ipairs(pin.classes or {}) do
            if class == name:lower() then return pin.id end
        end
    end
    if class == "" then class = (c.instance or ""):lower() end
    for _, app in ipairs(M.list()) do
        local id = app:get_id()
        if id and class ~= "" then
            local startup = app:get_startup_wm_class() or ""
            local executable = (app:get_executable() or ""):match("([^/]+)$") or ""
            if id:lower() == class .. ".desktop" or startup:lower() == class
                or executable:lower() == class then
                return "app:" .. id
            end
        end
    end
    return "class:" .. (class ~= "" and class or tostring(c.window))
end

return M
