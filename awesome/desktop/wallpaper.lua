local gears = require("gears")
local svg_surface = require("desktop.svg")
local apps = require("desktop.apps")
local config = require("desktop.config")
local p = require("desktop.theme").palette
local M = {}
local wallpaper

local function default_wallpaper()
    local file = assert(io.open(config.root .. "/assets/wallpaper.svg"))
    local svg = file:read("*a")
    file:close()
    return svg_surface((svg:gsub("@(%w+)@", p)))
end

function M.apply(s)
    if not wallpaper then
        if config.desktop.wallpaper then
            local err
            wallpaper, err = gears.surface.load_uncached_silently(apps.path(config.desktop.wallpaper), false)
            if err then apps.notice("Wallpaper unavailable", err) end
        end
        wallpaper = wallpaper or default_wallpaper()
    end
    gears.wallpaper.maximized(wallpaper, s, false)
end

return M
