#!/usr/bin/env bash
# Create, rename and delete files behind every view and watch each frame, in an
# isolated home with no desktop access. The views run side by side.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
bin=$(bash "$here/find-binary.sh" "${1:-}")
tmp=$(mktemp -d)
trap 'rm -r -- "$tmp"' EXIT
cp "$bin" "$tmp/fyzen-explorer"
cd "$tmp"
export FYZEN_TRASH=home FYZEN_DEVICES="$tmp/devices.json"
echo '[]' > "$FYZEN_DEVICES"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1 HISTFILE=/dev/null
unset WAYLAND_DISPLAY DISPLAY DBUS_SESSION_BUS_ADDRESS HYPRLAND_INSTANCE_SIGNATURE TERMINAL PROMPT_COMMAND
printf '#!/bin/sh\nexec /bin/bash --norc --noprofile -i\n' > "$tmp/test-shell"
chmod +x "$tmp/test-shell"
one() {
    local own="$tmp/$1" base="$tmp/$1/home/fyzen-live-fixture"
    mkdir -p "$base"/{a1,c1} "$own"
    mkdir -m700 "$own/rt"
    touch "$base"/{a2,a3.txt,c2.txt,c3.txt}
    HOME="$own/home" XDG_CONFIG_HOME="$own/config" XDG_DATA_HOME="$own/data" XDG_CACHE_HOME="$own/cache" \
        XDG_STATE_HOME="$own/state" XDG_RUNTIME_DIR="$own/rt" SHELL="$tmp/test-shell" \
        timeout 60 ./fyzen-explorer --no-dbus --view "$1" --width 1500 --height 1000 \
        --script "$here/live.js" "$base" > "$own/log" 2>&1
}
views=(stacks list grid racks)
pids=()
for view in "${views[@]}"; do one "$view" & pids+=($!); done
failed=0
for i in "${!views[@]}"; do
    wait "${pids[$i]}" || failed=1
    cat "${views[$i]}/log"
    grep -q LIVE_OK "${views[$i]}/log" || failed=1
    if grep -Eq 'qrc:|Error:|LIVE_FAILED|panicked' "${views[$i]}/log"; then failed=1; fi
done
exit "$failed"
