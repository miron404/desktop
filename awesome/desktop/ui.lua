local awful = require("awful")
local gears = require("gears")
local wibox = require("wibox")
local Pango = require("lgi").Pango
local config = require("desktop.config")
local p = require("desktop.theme").palette
local icons = require("desktop.icons")
local M = {}
local bold = Pango.FontDescription.from_string(config.font)
bold:set_weight("BOLD")
M.bold = bold:to_string()

function M.round(radius)
    return function(cr, width, height) gears.shape.rounded_rect(cr, width, height, radius) end
end

function M.label(text, color, font)
    local widget = wibox.widget.textbox()
    widget.font = font or config.font
    M.text(widget, text, color)
    return widget
end

function M.text(widget, text, color)
    widget.markup = '<span foreground="' .. (color or p.fg) .. '">' .. gears.string.xml_escape(text or "") .. '</span>'
end

function M.image(surface, size)
    local widget = wibox.widget.imagebox(surface)
    widget.forced_width, widget.forced_height = size, size
    return widget
end

function M.icon(name, size, color)
    return M.image(icons.symbol(name, color or p.muted), size)
end

function M.center(widget)
    return wibox.container.place(widget, "center", "center")
end

function M.row(spacing, ...)
    local row = wibox.layout.fixed.horizontal(...)
    row.spacing = spacing
    return row
end

function M.column(spacing, ...)
    local column = wibox.layout.fixed.vertical(...)
    column.spacing = spacing
    return column
end

function M.button(widget, action, options)
    options = options or {}
    local inset = options.pad or 8
    local box = wibox.container.background(wibox.container.margin(widget, inset, inset, options.vpad or 0,
        options.vpad or 0), options.bg, M.round(options.radius or 6))
    box.forced_height = options.height
    box:connect_signal("mouse::enter", function() box.bg = options.hover or p.raised end)
    box:connect_signal("mouse::leave", function() box.bg = options.bg end)
    if action then
        box:buttons(gears.table.join(awful.button({}, 1, function() action(box) end)))
    end
    return box
end

function M.rule(color)
    local widget = wibox.widget.separator()
    widget.color, widget.forced_height, widget.thickness = color or p.line, 1, 1
    return widget
end

function M.tooltip(widget, text)
    return awful.tooltip({ objects = { widget }, text = text, delay_show = 0.55 })
end

return M
