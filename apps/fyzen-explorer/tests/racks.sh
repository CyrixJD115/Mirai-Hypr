#!/usr/bin/env bash
# Point at, click and open racks near and far with real Qt events, in an
# isolated home with no desktop access.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
bin=$(bash "$here/find-binary.sh" "${1:-}")
tmp=$(mktemp -d)
trap 'rm -r -- "$tmp"' EXIT
cp "$bin" "$tmp/fyzen-explorer"
cd "$tmp"
export HOME="$tmp/home" XDG_DATA_HOME="$tmp/data" XDG_CACHE_HOME="$tmp/cache" XDG_RUNTIME_DIR="$tmp/rt" XDG_STATE_HOME="$tmp/state"
mkdir -m700 "$XDG_RUNTIME_DIR"
export FYZEN_TRASH=home FYZEN_DEVICES="$tmp/devices.json"
echo '[]' > "$FYZEN_DEVICES"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1
unset WAYLAND_DISPLAY DISPLAY DBUS_SESSION_BUS_ADDRESS HYPRLAND_INSTANCE_SIGNATURE
base="$HOME/fyzen-racks-fixture"
for i in $(seq -w 1 99); do
    mkdir -p "$base/d$i"/inner\ {a,b,c,d}
    echo hello > "$base/d$i/text.txt"
done
mkdir "$base/bytes"
{ printf RAKS; head -c 100000 /dev/zero; } > "$base/bytes/data.bin"
# With motion on and off.
for motion in true false; do
    export XDG_CONFIG_HOME="$tmp/config-$motion"
    mkdir -p "$XDG_CONFIG_HOME/furarchy"
    echo "{\"motion\":$motion}" > "$XDG_CONFIG_HOME/furarchy/hypr-shell.json"
    timeout 90 ./fyzen-explorer --no-dbus --view racks --width 1400 --height 860 \
        --script "$here/racks.js" "$base" 2>&1 | tee log
    grep -q RACKS_OK log
    if grep -Eq 'qrc:|Error:|RACKS_FAILED|panicked' log; then exit 1; fi
done
