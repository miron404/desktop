#!/usr/bin/env bash
set -euo pipefail
umask 077

source_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck source=install-common.sh
source "$source_dir/install-common.sh"

[[ $# -eq 0 ]] || fail "Usage: ./install.sh"
prepare_install_paths
lock_installation

for executable in awesome lua5.3 setxkbmap dbus-run-session python3; do
    command -v "$executable" >/dev/null || fail "Missing dependency: $executable (see docs/dependencies.md)."
done
if ! awesome --version | head -n 1 | grep -q '^awesome v4\.3\>'; then
    fail 'AwesomeWM 4.3 is required. See docs/dependencies.md.'
fi
lua5.3 - "$source_dir" <<'LUA' || fail "Could not initialize GIO or render SVG with GDK 3.0. See the error above and docs/dependencies.md."
package.path = arg[1] .. "/awesome/?.lua;" .. package.path
assert(require("lgi").Gio)
local render = require("desktop.svg")
local image = render('<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"/>')
assert(image:get_width() == 1 and image:get_height() == 1)
LUA

stage=$(mktemp -d "$config_root/.awesome-desktop-stage.XXXXXXXX")
saved=
committed=false
cleanup() {
    local status=$?
    if [[ $committed == false && -n $saved && ! -e $target && ! -L $target ]]; then
        mv -T -- "$saved" "$target" || :
    fi
    if [[ -d $stage ]]; then rm -rf -- "$stage"; fi
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

cp -a -- "$source_dir/awesome/." "$stage"
cp -- "$source_dir/"{install-common.sh,uninstall.sh} "$stage"
chmod u+x -- "$stage/"{start,startx,uninstall.sh}
printf 'awesome-desktop-v1\n' > "$stage/.awesome-desktop-managed"
if [[ -d $target && ! -L $target && -e $target/.awesome-desktop-managed ]] &&
   [[ -e $target/settings.local.lua || -L $target/settings.local.lua ]]; then
    cp -P -- "$target/settings.local.lua" "$stage/"
fi
awesome -k -c "$stage/rc.lua"

if [[ -e $target || -L $target ]]; then saved=$(archive_current); fi
mv -T -- "$stage" "$target"
committed=true
printf 'Installed in %s\n' "$target"
if [[ -n $saved ]]; then printf 'Backup: %s\n' "${saved%/config}"; fi
printf 'Start from a free TTY: %q\n' "$target/startx"
