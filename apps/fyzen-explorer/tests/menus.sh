#!/usr/bin/env bash
# Check the embedded QML twice, in an isolated home with no desktop access.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
bin=$(bash "$here/find-binary.sh" "${1:-}")
tmp=$(mktemp -d)
trap 'rm -r -- "$tmp"' EXIT
cp "$bin" "$tmp/fyzen-explorer"
cd "$tmp"
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data" XDG_CACHE_HOME="$tmp/cache" XDG_RUNTIME_DIR="$tmp/rt"
export XDG_STATE_HOME="$tmp/state"
mkdir -m700 "$XDG_RUNTIME_DIR"
export FYZEN_TRASH=home FYZEN_DEVICES="$tmp/devices.json"
echo '[]' > "$FYZEN_DEVICES"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1
unset WAYLAND_DISPLAY DISPLAY DBUS_SESSION_BUS_ADDRESS HYPRLAND_INSTANCE_SIGNATURE
base="$HOME/fyzen-menu-fixture"
mkdir -p "$base/folder"
touch "$base/note.txt" "$base/other.txt"
for marker in MENUS_SAVED MENUS_RESTORED; do
    if [[ $marker == MENUS_RESTORED ]]; then
        echo '{"motion":false}' > "$XDG_CONFIG_HOME/furarchy/hypr-shell.json"
    fi
    timeout 12 ./fyzen-explorer --no-dbus --view list --width 900 --height 560 \
        --script "$here/menus.js" "$base" 2>&1 | tee log
    grep -q "$marker" log
    if grep -Eq 'qrc:|Error:|MENUS_FAILED|panicked' log; then exit 1; fi
done
grep -Eq '"contextMenus": *\{\}' "$XDG_CONFIG_HOME/furarchy/fyzen-explorer/preferences.json"

mkdir -p "$base/folder/Projects/Long folder names/Assets/Environment/Materials/Textures/Coatings"
timeout 12 ./fyzen-explorer --no-dbus --view stacks --width 1440 --height 560 \
    --script "$here/navigation.js" "$base" 2>&1 | tee navigation.log
grep -q NAVIGATION_OK navigation.log
if grep -Eq 'qrc:|Error:|NAVIGATION_FAILED|panicked' navigation.log; then exit 1; fi
