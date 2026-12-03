local lgi = require("lgi")
local Gio, GLib = lgi.Gio, lgi.GLib
local dir = GLib.get_user_state_dir() .. "/awesome-desktop"
local file = Gio.File.new_for_path(dir .. "/preferences.ini")
local keyfile = GLib.KeyFile()
local M = {}
local dirty, writing
local callbacks = {}
pcall(keyfile.load_from_file, keyfile, file:get_path(), "NONE")

function M.get(key)
    local ok, value = pcall(keyfile.get_string, keyfile, "desktop", key)
    return ok and value or nil
end

local function flush()
    if writing or not dirty then return end
    dirty, writing = false, true
    local batch = callbacks
    callbacks = {}
    GLib.mkdir_with_parents(dir, tonumber("700", 8))
    file:replace_contents_async(keyfile:to_data(), nil, false, "PRIVATE", nil, function(object, result)
        local ok, saved, err = pcall(object.replace_contents_finish, object, result)
        writing = false
        if not ok or not saved then
            require("naughty").notify({ title = "Preferences could not be saved", text = tostring(err or saved) })
        end
        for _, callback in ipairs(batch) do callback(ok and saved) end
        flush()
    end)
end

function M.set(key, value, callback)
    if callback then callbacks[#callbacks + 1] = callback end
    keyfile:set_string("desktop", key, value)
    dirty = true
    flush()
end

return M
