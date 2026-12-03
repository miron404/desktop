local awful = require("awful")
local gears = require("gears")
local wibox = require("wibox")
local lgi = require("lgi")
local config = require("desktop.config")
local p = require("desktop.theme").palette
local apps = require("desktop.apps")
local icons = require("desktop.icons")
local menus = require("desktop.menus")
local popup = require("desktop.popup")
local state = require("desktop.state")
local ui = require("desktop.ui")
local Gio, GLib = lgi.Gio, lgi.GLib
local M = {}
local attrs = "standard::name,standard::display-name,standard::type,standard::is-hidden,standard::icon,access::can-execute"
local folder = Gio.File.new_for_path(config.desktop.folder and apps.path(config.desktop.folder)
    or GLib.get_user_special_dir("DIRECTORY_DESKTOP") or GLib.get_home_dir() .. "/Desktop")
local visible = config.desktop.show_icons
local saved_visibility = state.get("desktop-icons")
if saved_visibility ~= nil then visible = saved_visibility == "true" end
local views = {}
local entries = {}
local monitor, generation
local latest_click

local function open(entry)
    if entry.shortcut then
        if not entry.app or not entry.executable then
            apps.notice("Shortcut needs permission", "Mark this .desktop file as executable before launching it.")
            return
        end
        apps.launch(entry.app)
    else
        apps.open(entry.file:get_path())
    end
end

local selected = {}
local size = tonumber(state.get("desktop-icon-size")) or config.desktop.icon_size
local render

local function position_key(entry)
    return "position-" .. entry.file:get_uri():gsub(".", function(c) return ("%02x"):format(c:byte()) end)
end

local function resize_icons(delta)
    size = math.max(24, math.min(128, size + delta))
    state.set("desktop-icon-size", tostring(size))
    for s in pairs(views) do render(s) end
end

render = function(s)
    local view = views[s]
    if not view then return end
    local layout = view.widget
    layout:reset()
    if not visible or s ~= screen.primary or #entries == 0 then view.visible = false; return end
    local g, settings = s.geometry, config.desktop
    local origin_x, origin_y = g.x + 14, g.y + config.panel.height + 21
    local cell_w = math.max(settings.cell_width, size + 16)
    local cell_h = math.max(settings.cell_height, size + 36)
    local rows = math.max(1, math.floor((g.y + g.height - origin_y - config.dock.height) / cell_h))
    local cols = math.max(1, math.floor((g.width - 26) / cell_w))
    local occupied, slots, tiles = {}, {}, {}
    local function save(entry, slot)
        local col, row = math.floor(slot / rows), slot % rows
        local key, value = position_key(entry), ("%d,%d"):format(col, row)
        if state.get(key) ~= value then state.set(key, value) end
    end
    for _, entry in ipairs(entries) do
        local col, row = (state.get(position_key(entry)) or ""):match("^(%d+),(%d+)$")
        if col and tonumber(col) < cols and tonumber(row) < rows then
            local slot = tonumber(col) * rows + tonumber(row)
            if not occupied[slot] then occupied[slot], slots[entry] = entry, slot end
        end
    end
    local next_slot = 0
    for _, entry in ipairs(entries) do
        if not slots[entry] then
            while occupied[next_slot] do next_slot = next_slot + 1 end
            if next_slot < rows * cols then
                occupied[next_slot], slots[entry] = entry, next_slot
            end
        end
    end
    local function coords(slot)
        return math.floor(slot / rows) * cell_w, slot % rows * cell_h
    end
    local function paint()
        for entry, tile in pairs(tiles) do
            tile.bg = selected[entry.file:get_uri()] and p.raised or nil
        end
    end
    for entry, slot in pairs(slots) do
        local image = ui.image(icons.system(entry.icon, size)
            or icons.symbol(entry.directory and "folder" or "file", p.cyan), size)
        local label = ui.label(entry.name, "#ffffff")
        label.ellipsize = "end"
        local caption = wibox.container.background(wibox.container.margin(label, 5, 5, 1, 1), "#151723d9", ui.round(5))
        local tile = wibox.container.background(ui.center(ui.column(3, ui.center(image), ui.center(caption))), nil, ui.round(8))
        tiles[entry] = tile
        local x, y = coords(slot)
        layout:add_at(wibox.container.constraint(tile, "exact", cell_w - 4, cell_h - 4), { x = x + 14, y = y + 21 })
    end
    paint()
    local function at(x, y)
        local col, row = math.floor(x / cell_w), math.floor(y / cell_h)
        if col >= 0 and row >= 0 and col < cols and row < rows then return col * rows + row end
    end
    local function move_selection(entry, source, dest)
        local dc = math.floor(dest / rows) - math.floor(source / rows)
        local dr = dest % rows - source % rows
        local targets, count = {}, 0
        for item, slot in pairs(slots) do
            if item == entry or selected[item.file:get_uri()] then
                local col, row = math.floor(slot / rows) + dc, slot % rows + dr
                if col < 0 or col >= cols or row < 0 or row >= rows then return end
                targets[item] = col * rows + row
                count = count + 1
            end
        end
        if count == 1 and occupied[dest] then
            targets[occupied[dest]] = source
        else
            for _, target in pairs(targets) do
                if occupied[target] and not targets[occupied[target]] then return end
            end
        end
        for item, slot in pairs(slots) do save(item, targets[item] or slot) end
    end
    local function gesture(add)
        popup.close()
        if mousegrabber.isrunning() then return end
        local start = mouse.coords()
        local sx, sy = start.x - origin_x, start.y - origin_y
        local source = at(sx, sy)
        local entry = occupied[source]
        if not add and not (entry and selected[entry.file:get_uri()]) then selected = {} end
        if entry then
            local uri = entry.file:get_uri()
            selected[uri] = not add or not selected[uri] or nil
        end
        paint()
        local outline, moved
        mousegrabber.run(function(cursor)
            if not s.valid or not view.visible then return false end
            local x, y = cursor.x - origin_x, cursor.y - origin_y
            moved = moved or math.max(math.abs(x - sx), math.abs(y - sy)) >= config.drag_threshold
            if cursor.buttons[1] then
                if moved then
                    local px, py = math.min(x, sx), math.min(y, sy)
                    local w, h = math.abs(x - sx), math.abs(y - sy)
                    if entry then
                        px, py = coords(at(x, y) or source)
                        w, h = cell_w - 4, cell_h - 4
                    end
                    if not outline then
                        outline = wibox.container.background(nil, p.accent .. "25")
                        outline.shape_border_color, outline.shape_border_width = p.accent, 1
                        outline.shape = ui.round(3)
                        layout:add_at(outline, { x = px + 14, y = py + 21 })
                    end
                    outline.forced_width, outline.forced_height = math.max(1, w), math.max(1, h)
                    layout:move_widget(outline, { x = px + 14, y = py + 21 })
                end
                return true
            end
            if moved and entry then
                local dest = at(x, y)
                if dest and dest ~= source then
                    move_selection(entry, source, dest)
                end
            elseif moved then
                for candidate, slot in pairs(slots) do
                    local px, py = coords(slot)
                    if px < math.max(sx, x) and px + cell_w > math.min(sx, x)
                        and py < math.max(sy, y) and py + cell_h > math.min(sy, y) then
                        selected[candidate.file:get_uri()] = true
                    end
                end
            elseif entry and not add then
                selected = { [entry.file:get_uri()] = true }
                paint()
                local now = GLib.get_monotonic_time()
                if latest_click and latest_click.entry == entry and now - latest_click.time < 400000 then
                    open(entry)
                else
                    latest_click = { entry = entry, time = now }
                    return false
                end
            end
            latest_click = nil
            render(s)
            return false
        end, "left_ptr")
    end
    layout:buttons(gears.table.join(
        awful.button({}, 1, function() gesture(false) end),
        awful.button({ "Control" }, 1, function() gesture(true) end),
        awful.button({ "Control" }, 4, function() resize_icons(8) end),
        awful.button({ "Control" }, 5, function() resize_icons(-8) end),
        awful.button({}, 3, function()
            local pos = mouse.coords()
            local entry = occupied[at(pos.x - origin_x, pos.y - origin_y)]
            if not entry then M.menu(s); return end
            selected = { [entry.file:get_uri()] = true }
            paint()
            local list = ui.column(4, popup.heading(entry.name), ui.rule(),
                popup.item("Open", function() open(entry) end, ui.icon("file", 16)),
                popup.item("Open desktop folder", function() apps.open(folder:get_path()) end, ui.icon("folder", 16)))
            popup.open("desktop-file", s, "pointer", list, 258, 114)
        end)))
    view:geometry({ x = g.x, y = g.y + config.panel.height, width = g.width, height = g.height - config.panel.height })
    view.visible = true
end

local function refresh()
    generation = (generation or 0) + 1
    local current, batch = generation, {}
    local function done()
        if current ~= generation then return end
        table.sort(batch, function(a, b)
            if a.directory ~= b.directory then return a.directory end
            return a.name:lower() < b.name:lower()
        end)
        entries = batch
        for s in pairs(views) do render(s) end
    end
    folder:enumerate_children_async(attrs, "NONE", 0, nil, function(object, result)
        local ok, enumerator = pcall(object.enumerate_children_finish, object, result)
        if not ok or not enumerator then done(); return end
        local function next_files(iterator, response)
            local read, info_list = pcall(iterator.next_files_finish, iterator, response)
            if not read or not info_list or #info_list == 0 or current ~= generation then
                iterator:close_async(0, nil, function() end)
                done()
                return
            end
            for _, info in ipairs(info_list) do
                if not info:get_is_hidden() then
                    local name = info:get_name()
                    local file = folder:get_child(name)
                    local shortcut = name:match("%.desktop$") ~= nil
                    local app = shortcut and Gio.DesktopAppInfo.new_from_filename(file:get_path()) or nil
                    batch[#batch + 1] = { name = app and app:get_display_name() or info:get_display_name(),
                        file = file, shortcut = shortcut, app = app, icon = app and app:get_icon() or info:get_icon(),
                        directory = info:get_file_type() == "DIRECTORY",
                        executable = info:get_attribute_boolean("access::can-execute") }
                end
            end
            iterator:next_files_async(48, 0, nil, next_files)
        end
        enumerator:next_files_async(48, 0, nil, next_files)
    end)
end

local function toggle()
    visible = not visible
    state.set("desktop-icons", tostring(visible))
    for s in pairs(views) do render(s) end
end

local function new_folder(s)
    local label = ui.label("")
    local key = "desktop-new-folder"
    popup.open(key, s, "pointer", ui.column(8, popup.heading("New folder"), label), 285, 86)
    if not popup.is_open(key) then return end
    awful.prompt.run({
        prompt = "Name  ", textbox = label,
        exe_callback = function(name)
            if name == "" or name == "." or name == ".." or name:find("/", 1, true) then return end
            GLib.mkdir_with_parents(folder:get_path(), tonumber("755", 8))
            local child = folder:get_child(name)
            child:make_directory_async(0, nil, function(object, result)
                local ok, created, err = pcall(object.make_directory_finish, object, result)
                if not ok or not created then apps.notice("Could not create folder", tostring(err or created)) end
                refresh()
            end)
        end,
        done_callback = popup.close,
    })
end

function M.menu(s, anchor)
    local list = ui.column(3, popup.heading("Desktop"), ui.rule(),
        popup.item("Open desktop folder", function() apps.open(folder:get_path()) end, ui.icon("folder", 16)),
        popup.item("New folder…", function() new_folder(s) end, ui.icon("plus", 16)),
        popup.item("Larger icons", function() resize_icons(8) end, ui.icon("plus", 16)),
        popup.item("Smaller icons", function() resize_icons(-8) end, ui.icon("minimize", 16)),
        popup.item(visible and "Hide desktop icons" or "Show desktop icons", toggle, ui.icon("desktop", 16)),
        popup.item("Appearance", function() menus.themes(s, "pointer") end, ui.icon("palette", 16)),
        popup.item("Applications", function() menus.launcher(s) end, ui.icon("grid", 16)),
        popup.item("End Awesome session", function()
            local confirm = ui.column(4, popup.heading("End the session?", "Save your work in open windows first"),
                ui.rule(), popup.item("End session", awesome.quit, ui.icon("power", 16, p.red)),
                popup.item("Cancel", function() end, ui.icon("close", 16)))
            popup.open("desktop-logout", s, "pointer", confirm, 286, 145)
        end, ui.icon("power", 16)))
    popup.open("desktop-menu", s, anchor or "pointer", list, 246, 318)
end

function M.attach(s)
    local box = wibox({ screen = s, type = "desktop", bg = "#00000000", visible = false })
    box.widget = wibox.layout.manual()
    views[s] = box
    s:connect_signal("property::geometry", function() render(s) end)
    render(s)
end

function M.start()
    local debounce = gears.timer({ timeout = 0.17, single_shot = true, callback = refresh })
    local ok, result = pcall(folder.monitor_directory, folder, "NONE", nil)
    if ok and result then
        monitor = result
        monitor.on_changed = function() debounce:again() end
    end
    screen.connect_signal("removed", function(s)
        if views[s] then views[s].visible = false; views[s] = nil end
    end)
    screen.connect_signal("primary_changed", function() for s in pairs(views) do render(s) end end)
    refresh()
end

return M
