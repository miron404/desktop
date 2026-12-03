#!/usr/bin/env bash
set -euo pipefail
umask 077

repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
for executable in awesome awesome-client Xvfb xauth dbus-run-session xmessage python3 import identify; do
    command -v "$executable" >/dev/null || { printf 'Missing GUI test dependency: %s\n' "$executable" >&2; exit 1; }
done
export AWESOME_TEST_DIR
AWESOME_TEST_DIR=$(mktemp -d "/tmp/awesome-desktop-gui.XXXXXXXX")
xvfb=
cleanup() {
    local status=$?
    if [[ -n $xvfb ]]; then kill "$xvfb" 2>/dev/null || true; wait "$xvfb" 2>/dev/null || true; fi
    if (( status == 0 )); then rm -rf -- "$AWESOME_TEST_DIR"
    else printf 'Test logs kept in %s\n' "$AWESOME_TEST_DIR" >&2; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

export XAUTHORITY="$AWESOME_TEST_DIR/Xauthority"
export XDG_STATE_HOME="$AWESOME_TEST_DIR/state" XDG_CONFIG_HOME="$AWESOME_TEST_DIR/config"
export XDG_DATA_HOME="$AWESOME_TEST_DIR/data" XDG_CACHE_HOME="$AWESOME_TEST_DIR/cache"
mkdir -p -- "$XDG_STATE_HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME"
touch "$XAUTHORITY"
# Xvfb reads the authorization cookie at startup, before it announces its display.
cookie=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
xauth -q -f "$XAUTHORITY" add :0 MIT-MAGIC-COOKIE-1 "$cookie"

Xvfb -displayfd 3 -screen 0 1920x1080x24 -nolisten tcp -auth "$XAUTHORITY" \
    3>"$AWESOME_TEST_DIR/display" >"$AWESOME_TEST_DIR/xvfb.log" 2>&1 &
xvfb=$!
for (( i = 0; i < 100; i++ )); do
    if [[ -s $AWESOME_TEST_DIR/display ]] || ! kill -0 "$xvfb" 2>/dev/null; then break; fi
    if rg -m 1 -q 'failed to bind listener|Fatal server error' "$AWESOME_TEST_DIR/xvfb.log"; then break; fi
    sleep 0.05
done
if [[ ! -s $AWESOME_TEST_DIR/display ]]; then
    printf 'Xvfb did not start. The first lines of its log follow.\n' >&2
    head -n 12 "$AWESOME_TEST_DIR/xvfb.log" >&2
    exit 1
fi
export DISPLAY=":$(cat "$AWESOME_TEST_DIR/display")"
xauth -q -f "$XAUTHORITY" add "$DISPLAY" MIT-MAGIC-COOKIE-1 "$cookie"
dbus-run-session -- python3 "$repo_dir/tests/gui.py"
