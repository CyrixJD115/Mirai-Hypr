#!/usr/bin/env bash
# Test on an isolated 1920x1080 output with a private home and app list.
# After building Den in release mode, run tests/dock.sh build/test-dock.
if [[ -z ${INNER:-} ]]; then
    set -eu
    cd "$(dirname "$0")/.."
    out=$(realpath -m "${1:?pass a fresh output directory}")
    test ! -e "$out"
    test -x apps/target/release/den
    cargo build --release --locked --manifest-path tests/mouse/Cargo.toml --target-dir build/mouse
    export HOME="$out/user"
    export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
    export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
    mkdir -p "$XDG_DATA_HOME/applications"
    for n in a b c d e f; do
        cat >"$XDG_DATA_HOME/applications/dock-$n.desktop" <<APP
[Desktop Entry]
Name=Dock test $n
Type=Application
Icon=utilities-terminal
Exec=/usr/bin/touch "$out/started-$n"
APP
    done
    echo '{"startup":"none","voice":"off","hologram":true}' >"$out/settings.json"
    echo '{"dock":{"enable":true,"hide":"never","magnify":1.2,"pinnedApps":["dock-a","dock-b","dock-c","dock-d","dock-e"]},"policies":{"ai":1,"weeb":0},"updates":{"enableCheck":false}}' >"$out/config.json"
    unset AUDIO
    SHELL_JSON="$out/config.json" DESKTOP_JSON="$out/settings.json" \
        PART=run RUN='(set -e; source "$ROOT/tests/dock.sh")' tests/shell.sh "$out"
    grep -q 'Dock checks passed' "$out/run.log"
    if grep -E '(@dock/|@services/TaskbarApps|TypeError:|ReferenceError:|Binding loop)' "$out/shell.log"; then exit 1; fi
    exit
fi

[[ $FURARCHY_QUIET == 1 && "$HOME" == "$OUT/user" && -S "$XDG_RUNTIME_DIR/wl-host" ]] || return 2
trap 'echo "Failed at line $LINENO: $BASH_COMMAND"' ERR
mouse="$ROOT/build/mouse/release/mouse"
cfg="$XDG_CONFIG_HOME/furarchy/shell/config.json"
# Keep the pointer seat alive between gestures so that clients get leave events.
"$mouse" hover 500 300 100 &
device=$!
trap 'kill "$device" 2>/dev/null || true' EXIT
sleep .35
dockset() { den set "shell:dock.$1" "$2"; }
started() { hyprctl layers | grep -q 'namespace: furarchy-dock-start'; }
eventually() {
    for _ in {1..40}; do
        if "$@"; then return 0; fi
        sleep .1
    done
    echo "Timed out waiting for $*"
    return 1
}
pins() { jq -e ".dock.pinnedApps | $1" "$cfg" >/dev/null; }

# Sweep through the *middle* of successive buttons. The last one should
# remain clickable above the resting strip, where only the wave can reach.
for x in 825 879 933; do
    "$mouse" hover "$x" 1041 .08
    grim -g '540,920 840x160' "$OUT/wave-$x.png"
done
"$mouse" click 933 981
eventually test -e "$OUT/started-c"
"$mouse" drag 825 1041 987 1041
eventually pins '.[3] == "dock-a"'
test ! -e "$OUT/started-a"
"$mouse" drag 987 1041 825 740
sleep .3
pins '.[3] == "dock-a"'
"$mouse" click 755 1041
eventually started
shot start .5
wtype -k Tab
wtype "dock test f"
shot search .35
wtype -M ctrl -k p -m ctrl
eventually pins '.[-1] == "dock-f"'
wtype -k Return
eventually test -e "$OUT/started-f"
sleep .7
if started; then exit 1; fi

# Window grouping, live settings and hide/reveal without restarting the shell.
kitty --config NONE --class dock-live sleep 45 >"$OUT/kitty.log" 2>&1 &
client=$!
window_open() { hyprctl -j clients | jq -e 'any(.[]; .class == "dock-live")' >/dev/null; }
eventually window_open
sleep .5
for key in meterTemp meterDisk meterFan meterGpu meterBattery; do dockset "$key" true; done
dockset magnify 0.45
dockset design panel
shot panel 1
pins '.[3] == "dock-a" and .[-1] == "dock-f"'
dockset unfold true
dockset hide always
"$mouse" hover 500 500 .9
shot hidden .1
"$mouse" hover 60 1079 .7
"$mouse" click 60 1048
eventually started
"$mouse" click 1600 520
sleep .8
if started; then exit 1; fi
dockset hide never
for side in left right; do
    dockset side "$side"
    sleep .6
    x=31
    if [[ "$side" == right ]]; then x=1889; fi
    "$mouse" click "$x" 62
    eventually started
    shot "$side" .45
    wtype -k Escape
    sleep .6
    if started; then exit 1; fi
done
dockset design floating
dockset size 96
dockset separators line
shot crowded .6
dockset side bottom
dockset size 44
dockset indicator dots
den set desktop:hologram false
for style in minimal orbit floating; do dockset design "$style"; shot "$style" .8; done
kill "$client"
echo 'Dock checks passed'
