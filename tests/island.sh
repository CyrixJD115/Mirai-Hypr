#!/usr/bin/env bash
# Run the island and right sidebar in tests/shell.sh's private Hyprland.
if [[ -z ${INNER:-} ]]; then
    set -eu
    cd "$(dirname "$0")/.."
    out=$(realpath -m "${1:?pass a fresh output directory}")
    test ! -e "$out"
    mkdir -p "$out/cache"
    cargo build --release --locked --manifest-path tests/mouse/Cargo.toml --target-dir build/mouse
    # Test real clicks without recording, uploading or launching a browser.
    cp -a "${SHELL_DIR:-$PWD/shell}" "$out/shell"
    cat > "$out/shell/scripts/musicRecognition/recognize-music.sh" <<'EOF'
#!/bin/sh
echo "$$ $*" >> "$OUT/matches"
exec sleep 30
EOF
    echo 'echo "$*" >> "$OUT/images"' > "$out/shell/scripts/images/lens-search.sh"
    # Keep real notification and clipboard history out of the screenshots.
    export XDG_CACHE_HOME="$out/cache"
    mkdir -p "$XDG_CACHE_HOME/quickshell/notifications"
    echo '[]' > "$XDG_CACHE_HOME/quickshell/notifications/notifications.json"
    printf 'Island clipboard check' | cliphist -db-path "$XDG_CACHE_HOME/cliphist/db" store
    echo '{"island":{"enable":true,"replaceBarMiddle":false,"screens":"all"},"updates":{"enableCheck":false}}' > "$out/config.json"
    echo '{"startup":"none","theme":"furarchy-vortex","hologram":true}' > "$out/settings.json"
    SHELL_DIR="$out/shell" DESKTOP_JSON="$out/settings.json" SHELL_JSON="$out/config.json" \
        PART=run RUN='(set -e; source "$ROOT/tests/island.sh")' tests/shell.sh "$out"
    grep -q 'Island checks passed' "$out/run.log"
    if grep -E 'WARN scene:.*(island/|overview/|sidebarRight/|Notification)|TypeError:|ReferenceError:|Binding loop' "$out/shell.log"; then exit 1; fi
    exit
fi
[[ ${PART:-} == run && ${FURARCHY_QUIET:-} == 1 && -S "$XDG_RUNTIME_DIR/wl-host" && $SH == "$OUT/shell" ]] || return 2
click() { "$ROOT/build/mouse/release/mouse" click "$@"; }
check_selector() {
    # It comes when the picture of the screen is there, which takes longer on a busy computer.
    for _ in $(seq 80); do hyprctl layers | grep -q 'namespace: quickshell:regionSelector' && break; sleep .1; done
    hyprctl layers | grep -q 'namespace: quickshell:regionSelector'
    sleep .4
    wtype -k Escape
    for _ in $(seq 40); do hyprctl layers | grep -q 'namespace: quickshell:regionSelector' || break; sleep .1; done
    sleep .3
    [[ ! -e "$OUT/images" ]]
}
check_music() {
    local pid
    click "$1" "$2"
    sleep .35
    [[ $(wc -l < "$OUT/matches") == "$3" ]]
    tail -1 "$OUT/matches" | grep -q -- "-p songrec -s $4 "
    pid=$(tail -1 "$OUT/matches" | cut -d' ' -f1)
    kill -0 "$pid"
    click "$1" "$2"
    sleep .35
    if kill -0 "$pid" 2>/dev/null; then return 1; fi
}

# Both shortcut identifiers must operate the same window, with one query.
press quickshell:overviewEmojiToggle
shot compact .7
wtype '=34+8'
sleep .4
press furarchy:island
shot expanded .7
[[ $(hyprctl layers | grep -c 'namespace: furarchy-island') == 1 ]]
if hyprctl layers | grep -q 'namespace: quickshell:overview'; then exit 1; fi
wtype -k Return
sleep .4
[[ $(timeout 2 wl-paste) == 42 ]]

# Verify that a third press closes and the next first press accepts typing.
press furarchy:island
sleep .45
press furarchy:island
shot home .7
press furarchy:island
sleep .5
press furarchy:island
sleep .5
wtype ':fox'
shot emoji .6
wtype -k Return
sleep .4
[[ $(timeout 2 wl-paste) == 🦊 ]]

press quickshell:overviewClipboardToggle
shot clipboard .7
wtype -k Return
sleep .5
[[ $(timeout 2 wl-paste) == 'Island clipboard check' ]]

press quickshell:overviewWorkspacesToggle
shot desktops .8
press quickshell:overviewWorkspacesToggle
sleep .4
ui sidebarRight open
shot empty .7
ui sidebarRight close
sleep .4
python3 "$ROOT/tests/player.py" "$SH/assets/furarchy-mark.png" > "$OUT/player.log" &
player=$!
trap 'kill "$player" 2>/dev/null || true' EXIT
shot media 1.2
click 960 60
shot compact-media .7
click 911 80
click 947 80
click 947 80
click 983 80
"$ROOT/build/mouse/release/mouse" drag 904 119 1090 119
sleep .3
grep -q Previous "$OUT/player.log"
grep -q Next "$OUT/player.log"
grep -q SetPosition "$OUT/player.log"
[[ $(grep -cE 'Play|Pause' "$OUT/player.log") == 2 ]]
check_music 1170 80 1 monitor
# An empty query leaves the song visible. The first key still reaches search.
wtype '=8+3'
sleep .5
wtype -k Return
sleep .4
[[ $(timeout 2 wl-paste) == 11 ]]
press furarchy:island
sleep .5
wtype 'kitty'
sleep .3
wtype -M ctrl -k a -m ctrl -k BackSpace
shot compact-restored .6
# A single click starts selection. The sliders only open settings, and
# switching pages must leave the quick actions under the pointer.
click 1126 80
check_selector
press furarchy:island
sleep .5
press furarchy:island
shot floating .7
click 1314 435
shot music-options .55
[[ $(wc -l < "$OUT/matches") == 1 ]]
click 1154 540
check_music 1240 435 2 input
click 1160 435
shot image-options .55
if hyprctl layers | grep -q 'namespace: quickshell:regionSelector'; then exit 1; fi
click 1070 435
check_selector
press furarchy:island
sleep .5
check_music 1170 80 3 input
press furarchy:island
sleep .5
notify-send -a Terminal 'First task' 'Build complete'
notify-send -a Terminal 'Second task' 'Tests complete'
shot notice .8
wtype -k Escape
sleep .4
notify-send -a Calendar 'Design review' 'Starts in 10 minutes'
notify-send -a Updates 'Updates available' '12 packages ready'
press furarchy:control
shot history .9
ui sidebarRight close
sleep .35
ui sidebarRight open
shot reopened .6
ui sidebarRight close
echo 'Island checks passed'
