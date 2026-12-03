local wibox = require("wibox")
local config = require("desktop.config")
local p = require("desktop.theme").palette
local ui = require("desktop.ui")
local M = {}
local active

function M.close()
    if active then
        active.box.visible = false
        active = nil
    end
end

function M.is_open(key)
    return active and active.key == key
end

function M.for_screen(s, anchor)
    return active and active.screen == s and active.anchor == anchor
end

function M.open(key, s, anchor, content, width, height, position)
    if active and active.key == key and active.screen == s then
        M.close()
        return
    end
    M.close()
    local g, cursor = s.geometry, position or mouse.coords()
    local x, y = cursor.x - width / 2, g.y + config.panel.height + 8
    if anchor == "left" then x = g.x + 12 end
    if anchor == "bottom" then y = g.y + g.height - config.dock.height - height - 8 end
    if anchor == "pointer" then x, y = cursor.x, cursor.y end
    x = math.floor(math.max(g.x + 6, math.min(x, g.x + g.width - width - 8)))
    y = math.floor(math.max(g.y + 6, math.min(y, g.y + g.height - height - 8)))
    local box = wibox({
        screen = s, x = x, y = y, width = width, height = height, visible = true, ontop = true,
        bg = p.surface, fg = p.fg, border_width = 1, border_color = p.line, shape = ui.round(12),
    })
    box.widget = wibox.container.margin(content, 12, 12, 10, 10)
    active = { key = key, screen = s, box = box, anchor = anchor }
end

function M.heading(title, detail)
    local heading = ui.column(2, ui.label(title, p.fg, ui.bold))
    if detail then heading:add(ui.label(detail, p.muted)) end
    return heading
end

function M.item(title, action, icon, trailing)
    local row = wibox.layout.align.horizontal()
    local label = ui.label(title, action and p.fg or p.muted)
    label.ellipsize = "end"
    row:set_middle(label)
    if icon then row:set_left(wibox.container.margin(ui.center(icon), 0, 9, 0, 0)) end
    if trailing then row:set_right(wibox.container.margin(ui.center(trailing), 8, 0, 0, 0)) end
    return ui.button(row, action and function() M.close(); action() end, { height = 30 })
end

return M
