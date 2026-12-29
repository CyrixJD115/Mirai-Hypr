#!/usr/bin/env bash
# Drag selections, edit names in place and close the window with real Qt
# mouse and keyboard events, in an isolated home with no desktop access.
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
unset WAYLAND_DISPLAY DISPLAY DBUS_SESSION_BUS_ADDRESS HYPRLAND_INSTANCE_SIGNATURE TERMINAL
# Stand in for a terminal, chosen in Den.
mkdir "$tmp/bin"
printf '#!/bin/sh\necho "$PWD $*" >> "%s/terminal.log"\n' "$tmp" > "$tmp/bin/test-terminal"
chmod +x "$tmp/bin/test-terminal"
export PATH="$tmp/bin:$PATH"
mkdir -p "$XDG_CONFIG_HOME/furarchy"
echo '{"terminal":"test-terminal --new","motion":false}' > "$XDG_CONFIG_HOME/furarchy/hypr-shell.json"
# A shell that saves its history at every prompt, as zsh does.
printf '#!/bin/sh\nexec /bin/bash --norc --noprofile -i\n' > "$tmp/bin/test-shell"
chmod +x "$tmp/bin/test-shell"
for view in list grid stacks racks; do
    base="$HOME/$view/fyzen-selection-fixture"
    mkdir -p "$base/folder"
    for i in $(seq -w 1 60); do echo "$i" > "$base/file $i.txt"; done
    timeout 40 ./fyzen-explorer --no-dbus --view "$view" --width 1260 --height 700 \
        --script "$here/selection.js" "$base" 2>&1 | tee log
    grep -q SELECTION_OK log
    if grep -Eq 'qrc:|Error:|SELECTION_FAILED|panicked' log; then exit 1; fi
    grep -qx 01 "$base/first.txt"
    grep -qx 02 "$base/second.txt"
    test -d "$base/made here"
    test ! -e "$base/discarded.txt"
    grep -qxF "$base/folder --new" terminal.log
    # Only a few files, so that there is empty space below them.
    base="$HOME/$view/fyzen-empty-space-fixture"
    mkdir -p "$base"
    for i in 1 2 3; do echo "$i" > "$base/file $i.txt"; done
    timeout 40 ./fyzen-explorer --no-dbus --view "$view" --width 1260 --height 700 \
        --script "$here/empty-space.js" "$base" 2>&1 | tee log
    grep -q EMPTY_SPACE_OK log
    if grep -Eq 'qrc:|Error:|SELECTION_FAILED|panicked' log; then exit 1; fi
    # Animations on, to see that none of them starts over.
    base="$HOME/$view/fyzen-refresh-fixture"
    mkdir -p "$base"/{one,two}/{x,y,z}
    for i in a b c d; do echo "$i" > "$base/$i.txt"; done
    XDG_CONFIG_HOME="$tmp/animated" SHELL="$tmp/bin/test-shell" HISTFILE=/dev/null \
        PROMPT_COMMAND="echo > '$base/.history.new'; mv '$base/.history.new' '$base/.history'" \
        timeout 40 ./fyzen-explorer --no-dbus --view "$view" --width 1500 --height 900 \
        --script "$here/refresh.js" "$base" 2>&1 | tee log
    grep -q REFRESH_OK log
    if grep -Eq 'qrc:|Error:|SELECTION_FAILED|panicked' log; then exit 1; fi
done
