local GLib = require("lgi").GLib
local root = assert(debug.getinfo(1, "S").source:sub(2):match("^(.*)/desktop/config%.lua$"))
local config = dofile(root .. "/settings.lua")

local function merge(base, overrides)
    for key, value in pairs(overrides) do
        if type(value) == "table" and type(base[key]) == "table"
            and next(value) ~= nil and value[1] == nil and base[key][1] == nil then
            merge(base[key], value)
        else
            base[key] = value
        end
    end
end

local local_path = os.getenv("AWESOME_DESKTOP_SETTINGS") or root .. "/settings.local.lua"
if GLib.file_test(local_path, "IS_REGULAR") then
    merge(config, dofile(local_path))
end
config.root = root
config.modkey = config.modkey or "Mod4"
config.fixture = config.fixture or os.getenv("AWESOME_DESKTOP_FIXTURE") == "1"
return config
