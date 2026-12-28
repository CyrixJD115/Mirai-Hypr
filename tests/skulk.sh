#!/bin/bash
# Runs Skulk's window in an invisible KWin and saves a picture of it.
# usage: tests/skulk.sh OUT.png [WAIT ms] [SCRIPT] [WxH]
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=${SKULK:-$ROOT/apps/target/release/skulk}
if [ -z "${INNER:-}" ]; then
    export OUT; OUT=$(realpath -m "$1"); shift
    # Its own bus and runtime folder. A running engine is shared, else one is started in there.
    RT=$(mktemp -d); chmod 700 "$RT"
    [ -S "/run/user/$UID/skulk.sock" ] && ln -s "/run/user/$UID/skulk.sock" "$RT/"
    # A bus that starts nothing: portals would outlive the test.
    echo '<busconfig><type>session</type><listen>unix:tmpdir=/tmp</listen><policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>' >"$RT/bus.conf"
    INNER=1 XDG_RUNTIME_DIR=$RT dbus-run-session --config-file="$RT/bus.conf" -- "$0" "$@" 2>/dev/null; code=$?
    find "$RT" -xdev -depth -delete 2>/dev/null
    exit $code
fi
SOCK=skulk-test-$$
unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE
REAL=$XDG_RUNTIME_DIR
IFS=x read -r W H <<<"${3:-1360x840}"
kwin_wayland --virtual --width "$W" --height "$H" --no-lockscreen --no-global-shortcuts --socket "$SOCK" >/dev/null 2>&1 & K=$!
trap 'kill $K 2>/dev/null; rm -f "$REAL/$SOCK" "$REAL/$SOCK.lock"' EXIT
for _ in $(seq 60); do [ -S "$REAL/$SOCK" ] && break; sleep .1; done
WAIT=${1:-14000}
QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=wayland WAYLAND_DISPLAY=$SOCK timeout $((WAIT / 1000 + 30)) \
    "$BIN" --capture "$OUT" --wait "$WAIT" ${2:+--script "$2"} --size "${W}x$H" 2>&1 | sort | uniq -c | sort -rn | head -20
[ -s "$OUT" ] && echo "ok    $OUT" || { echo "FAIL  no picture"; exit 1; }
