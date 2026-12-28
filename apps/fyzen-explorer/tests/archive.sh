#!/usr/bin/env bash
# Isolated end-to-end test for ZIP, tar.xz, preview, destinations and collisions.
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
base="$HOME/fyzen-archive-fixture"
mkdir -p "$base/chosen"
printf 'original UTF-8 content · β\n' > "$base/sample.txt"
timeout 25 ./fyzen-explorer --no-dbus --view list --width 900 --height 560 \
    --script "$here/archive.js" "$base" 2>&1 | tee log
grep -q ARCHIVE_PASSED log
if grep -Eq 'qrc:|Error:|ARCHIVE_FAILED|panicked' log; then exit 1; fi
for member in "sample (2).txt" "Bundle/sample.txt" "chosen/sample.txt"; do
    cmp "$base/sample.txt" "$base/$member"
done
test -s "$base/sample.txt.zip"
test -s "$base/Bundle.tar.xz"
