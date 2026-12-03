#!/usr/bin/env bash
set -euo pipefail

repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
cd "$repo_dir"
awesome --version | head -n 1 | grep -E '^awesome v4\.3\>'
awesome -k -c "$repo_dir/awesome/rc.lua"
while IFS= read -r -d '' file; do luac -p "$file"; done < <(find awesome -name '*.lua' -print0)
luacheck awesome tests/widgets.lua
bash -n install.sh uninstall.sh install-common.sh awesome/start awesome/startx
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT

export HOME="$work" XDG_CONFIG_HOME="$work/config" XDG_STATE_HOME="$work/state"
target="$XDG_CONFIG_HOME/awesome-desktop"
mkdir -p -- "$target"
printf 'Previous user data\n' > "$target/original"
# Catch implicit GDK selection even on a host that only has the GTK 3 typelib.
cat > "$work/require-gdk3.lua" <<'LUA'
local gi = require("lgi.core").gi
local load_namespace = gi.require
gi.require = function(name, version)
    if name == "Gdk" then
        assert(version == "3.0", "GDK 3.0 must be selected explicitly")
    end
    return load_namespace(name, version)
end
LUA
LUA_INIT_5_3="@$work/require-gdk3.lua" ./install.sh
original=$(./uninstall.sh --list)
test -f "$XDG_CONFIG_HOME/awesome-desktop-backups/$original/config/original"
printf 'return { fixture = true }\n' > "$target/settings.local.lua"
./install.sh
grep -F 'fixture = true' "$target/settings.local.lua"
./uninstall.sh --rollback "$original"
test -f "$target/original"
if ./uninstall.sh; then printf 'Unexpected removal of unmanaged data\n' >&2; exit 1; fi
./install.sh
removal=$(./uninstall.sh)
printf '%s\n' "$removal"
test ! -e "$target"
./uninstall.sh --rollback "${removal##*/}"
test -f "$target/rc.lua"
printf 'Installer, preservation, removal and rollback verified.\n'

lua5.3 - <<'LUA'
package.path = "./awesome/?.lua;" .. package.path
local GLib = require("lgi").GLib
local loop = GLib.MainLoop()
local state = require("desktop.state")
local svg = require("desktop.svg")
local f = assert(io.open("awesome/assets/wallpaper.svg"))
local source = f:read("*a")
f:close()
local image = svg((source:gsub("@%w+@", "#7284a0")))
assert(image:get_width() == 1920 and image:get_height() == 1080)
for _, name in ipairs({ "grid", "wifi", "keyboard", "minimize", "maximize", "close" }) do
    assert(require("desktop.icons").symbol(name, "#aaccff"):get_width() == 24)
end
local complete = false
state.set("theme", "everforest")
state.set("desktop-icons", "false", function(ok) complete = ok; loop:quit() end)
GLib.timeout_add(GLib.PRIORITY_DEFAULT, 1500, function() loop:quit(); return false end)
loop:run()
assert(complete and state.get("theme") == "everforest" and state.get("desktop-icons") == "false")
local saved = assert(io.open(GLib.get_user_state_dir() .. "/awesome-desktop/preferences.ini"))
assert(saved:read("*a"):find("desktop%-icons=false"))
saved:close()
print("SVG decoding and asynchronous settings persistence verified.")
LUA
python3 awesome/helpers/sample.py | awk -F '\t' '
    $1 == "cpu_total" && $2 >= 0 { cpu = 1 }
    $1 == "mem_total" && $2 > 0 { mem = 1 }
    END { exit !(cpu && mem) }'
printf 'Linux CPU and memory counters verified.\n'
XDG_STATE_HOME="$work/widgets-state" lua5.3 tests/widgets.lua
