local awful = require("awful")
local wibox = require("wibox")
local config = require("desktop.config")
local apps = require("desktop.apps")
local icons = require("desktop.icons")
local state = require("desktop.state")
local p = require("desktop.theme").palette
local themes = require("desktop.theme").palettes
local ui = require("desktop.ui")
local popup = require("desktop.popup")
local M = {}

function M.themes(s, anchor)
    local list = ui.column(4, popup.heading("Appearance", "Choose a desktop theme"), ui.rule())
    for _, id in ipairs({ "tokyo-night", "catppuccin-mocha", "everforest" }) do
        local theme = themes[id]
        list:add(popup.item(theme.name, function()
            if p.id ~= id then
                state.set("theme", id, function(ok) if ok then awesome.restart() end end)
            end
        end, ui.icon("palette", 16, theme.accent), p.id == id and ui.icon("check", 15, p.accent) or nil))
    end
    popup.open("themes", s, anchor or "left", list, 245, 171)
end

function M.calendar(s)
    local calendar = wibox.widget.calendar.month(os.date("*t"), config.font)
    calendar.week_numbers = false
    calendar.start_sunday = false
    calendar.spacing = 8
    local content = ui.column(8, popup.heading(os.date("%A, %d %B"), os.date("%Y")), ui.rule(), calendar)
    popup.open("calendar", s, "top", content, 298, 253)
end

function M.launcher(s)
    local app_list = apps.list()
    local results = ui.column(3)
    local search = ui.label("Type to filter applications", p.muted)
    local entries = {}
    local function refresh(query)
        entries = {}
        results:reset()
        query = (query or ""):lower()
        for _, app in ipairs(app_list) do
            local name = app:get_display_name()
            if name:lower():find(query, 1, true) then
                entries[#entries + 1] = app
                if #entries <= 6 then
                    local image = icons.system(app:get_icon(), 20)
                    results:add(popup.item(name, function() apps.launch(app) end,
                        image and ui.image(image, 20) or ui.icon("desktop", 17)))
                end
            end
        end
        if #entries == 0 then results:add(popup.item("No matching applications")) end
    end
    refresh("")
    local search_box = ui.button(ui.row(9, ui.center(ui.icon("search", 17)), search), function()
        awful.prompt.run({
            prompt = "<b>Search</b>  ", textbox = search, changed_callback = refresh,
            exe_callback = function()
                if entries[1] then popup.close(); apps.launch(entries[1]) end
            end,
            done_callback = function() ui.text(search, "Type to filter applications", p.muted) end,
        })
    end, { bg = p.panel, height = 32 })
    local list = ui.column(5, popup.heading("Applications"), search_box, results, ui.rule(),
        popup.item("Terminal", function() apps.spawn(config.terminal) end, ui.icon("terminal", 16)),
        popup.item("Appearance", function() M.themes(s) end, ui.icon("palette", 16)),
        popup.item("Browse all applications", apps.available(config.app_search) and function()
            apps.spawn(config.app_search)
        end or nil, ui.icon("grid", 16)))
    popup.open("launcher", s, "left", list, 312, 393)
end

return M
