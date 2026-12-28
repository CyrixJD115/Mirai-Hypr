#!/usr/bin/env bash
# Start only the packaged executable. No Den files, compositor, or user shell.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
bin=$(bash "$here/find-binary.sh" "${1:-}")
tmp=$(mktemp -d)
trap 'rm -r -- "$tmp"' EXIT
cp "$bin" "$tmp/fyzen-explorer"
cd "$tmp"
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data"
export XDG_CACHE_HOME="$tmp/cache" XDG_STATE_HOME="$tmp/state" XDG_RUNTIME_DIR="$tmp/rt"
mkdir -m700 "$XDG_RUNTIME_DIR"
export FYZEN_TRASH=home FYZEN_DEVICES="$tmp/devices.json"
echo '[]' > "$FYZEN_DEVICES"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1
unset WAYLAND_DISPLAY DISPLAY DBUS_SESSION_BUS_ADDRESS HYPRLAND_INSTANCE_SIGNATURE
base="$HOME/fyzen-motion-fixture"
mkdir -p "$base/other"
touch "$base/left.txt" "$base/other/right.txt"
for phase in SAVED RESTORED; do
    timeout 25 ./fyzen-explorer --no-dbus --settings --script "$here/motion.js" "$base" 2>&1 | tee log
    grep -q "MOTION_$phase" log
    if grep -Eq 'qrc:|Error:|MOTION_FAILED|panicked' log; then exit 1; fi
done
test ! -e "$XDG_CONFIG_HOME/furarchy/hypr-shell.json"
grep -qx '{}' "$XDG_CONFIG_HOME/furarchy/fyzen-explorer/appearance.json"
