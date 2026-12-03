local lgi = require("lgi")
local config = require("desktop.config")
local svg_surface = require("desktop.svg")
local paths = {
    grid = '<rect x="4" y="4" width="6" height="6" rx="1"/><rect x="14" y="4" width="6" height="6" rx="1"/><rect x="4" y="14" width="6" height="6" rx="1"/><rect x="14" y="14" width="6" height="6" rx="1"/>',
    cpu = '<rect x="6" y="6" width="12" height="12" rx="2"/><path d="M9 9h6v6H9zM9 3v3m6-3v3M9 18v3m6-3v3M3 9h3m-3 6h3m12-6h3m-3 6h3"/>',
    temp = '<path d="M10 14V6a2 2 0 014 0v8a4 4 0 11-4 0zM12 10v8"/><circle cx="12" cy="17.5" r="1"/>',
    ram = '<rect x="3" y="7" width="18" height="10" rx="2"/><path d="M7 11h2m2 0h2m2 0h2M7 17v3m5-3v3m5-3v3"/>',
    network = '<path d="M7 19V5m-4 4l4-4 4 4m6-4v14m-4-4l4 4 4-4"/>',
    wifi = '<path d="M3 9a14 14 0 0118 0M6 12a9 9 0 0112 0m-9 3a4.5 4.5 0 016 0"/><circle cx="12" cy="18" r=".8"/>',
    wifi_weak = '<path d="M6 12a9 9 0 0112 0m-9 3a4.5 4.5 0 016 0"/><circle cx="12" cy="18" r=".8"/>',
    offline = '<path d="M3 9a14 14 0 0115-2M6 12a9 9 0 018-2m-5 5a4.5 4.5 0 014-.8M3 3l18 18"/><circle cx="12" cy="18" r=".8"/>',
    speaker = '<path d="M3 9h4l5-4v14l-5-4H3zM15 9a4 4 0 010 6m2-8a7 7 0 010 10"/>',
    mute = '<path d="M3 9h4l5-4v14l-5-4H3zM16 10l5 5m0-5l-5 5"/>',
    keyboard = '<rect x="3" y="6" width="18" height="12" rx="2"/><path d="M6 10h1m3 0h1m3 0h1m3 0h.1M8 14h8"/>',
    close = '<path d="M6 6l12 12m0-12L6 18"/>',
    minimize = '<path d="M6 15h12"/>',
    maximize = '<rect x="6" y="6" width="12" height="12" rx="1.5"/>',
    restore = '<path d="M9 6h9v9M6 9h9v9H6z"/>',
    search = '<circle cx="10.5" cy="10.5" r="5.5"/><path d="M15 15l4 4"/>',
    folder = '<path d="M3 7a2 2 0 012-2h5l2 2h7a2 2 0 012 2v8a2 2 0 01-2 2H5a2 2 0 01-2-2z"/>',
    terminal = '<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M7 9l3 3-3 3m6 0h4"/>',
    browser = '<circle cx="12" cy="12" r="8"/><ellipse cx="12" cy="12" rx="3.5" ry="8"/><path d="M4 12h16"/>',
    file = '<path d="M6 3h8l4 4v14H6zM13 3v5h5m-9 5h6m-6 4h6"/>',
    palette = '<path d="M12 4a8 8 0 100 16h1a2 2 0 001.5-3.3 1.5 1.5 0 011.1-2.5H18a2 2 0 002-2A8 8 0 0012 4z"/><path d="M8 10h.1M11 7.5h.1m4.5 1h.1M7.5 14h.1"/>',
    layout = '<rect x="4" y="5" width="16" height="14" rx="2"/><path d="M11 5v14m0-7h9"/>',
    desktop = '<rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8m-4-4v4"/>',
    check = '<path d="M5 12l4 4L19 6"/>',
    plus = '<path d="M12 5v14M5 12h14"/>',
    power = '<path d="M12 3v8m-5-5a8 8 0 1010 0"/>',
}

local M = {}
local symbols, system_icons = {}, {}
local ok, Gtk = pcall(function() return lgi.require("Gtk", "3.0") end)
local theme
if ok then
    theme = Gtk.IconTheme.new()
    theme:set_custom_theme(config.icon_theme)
end

local function render(key, path, color)
    if not symbols[key] then
        local svg = string.format(
            '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><g fill="none" stroke="%s" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round">%s</g></svg>',
            color, path)
        symbols[key] = svg_surface(svg)
    end
    return symbols[key]
end

function M.symbol(name, color)
    return render(name .. color, assert(paths[name], name), color)
end

function M.battery(value, charging, color)
    local level = value and math.max(0, math.min(5, math.floor(value / 20 + 0.5))) or 0
    local path = '<rect x="3" y="7" width="17" height="10" rx="2"/><path d="M22 10v4"/>'
    if charging then
        path = path .. '<path d="M12 8.5l-2 4h3l-2 3"/>'
    elseif level > 0 then
        path = path .. string.format('<rect x="5.5" y="9.5" width="%.1f" height="5" rx=".5" fill="%s" stroke="none"/>',
            level * 2.4, color)
    end
    return render("battery" .. level .. tostring(charging) .. color, path, color)
end

function M.system(icon, size)
    if not theme or not icon then return nil end
    local key = (type(icon) == "string" and icon or icon:to_string() or tostring(icon)) .. ":" .. size
    if system_icons[key] == nil then
        local info
        if type(icon) == "string" then
            info = theme:lookup_icon(icon, size, 0)
        else
            info = theme:lookup_by_gicon(icon, size, 0)
        end
        system_icons[key] = info and info:get_filename() or false
    end
    return system_icons[key] or nil
end

return M
