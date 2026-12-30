#!/usr/bin/env bash
# The parts apps, start and meter in panels, on an isolated 1920x1080 output with a
# private home and app list.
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
Actions=second;

[Desktop Action second]
Name=A second way
Exec=/usr/bin/touch "$out/second-$n"
APP
    done
    cat >"$XDG_DATA_HOME/applications/dock-live.desktop" <<APP
[Desktop Entry]
Name=Live windows
Type=Application
Icon=kitty
Exec=kitty --config NONE --class dock-live sleep 90
APP
    echo '{"startup":"none","voice":"off","hologram":true}' >"$out/settings.json"
    echo '{"dock":{"enable":true,"pinnedApps":["dock-a","dock-b","dock-c","dock-d","dock-e"]},"policies":{"ai":1,"weeb":0},"updates":{"enableCheck":false}}' >"$out/config.json"
    cat >"$out/panels.json" <<'PANELS'
{"main":"","panels":[
 {"id":"dock","name":"Dock","screens":[],"set":{"edge":"bottom","design":"floating","fit":"content","thick":62,"icon":44,"magnify":1.2,"margin":10},
  "parts":[{"id":"start","kind":"start","set":{}},{"id":"apps","kind":"apps","set":{}}]},
 {"id":"small","name":"Small","screens":[],"set":{"edge":"top","fit":"fill","thick":30,"icon":20},
  "parts":[{"id":"tasks","kind":"apps","set":{"group":"window","titles":true,"pins":false}},{"id":"gap","kind":"space","set":{}},
   {"id":"cpu","kind":"meter","set":{"metric":"cpu"}},{"id":"disk","kind":"meter","set":{"metric":"disk"}}]}]}
PANELS
    unset AUDIO
    SHELL_JSON="$out/config.json" DESKTOP_JSON="$out/settings.json" PANELS_JSON="$out/panels.json" \
        PART=run RUN='(set -e; source "$ROOT/tests/dock.sh")' tests/shell.sh "$out"
    grep -q 'Dock checks passed' "$out/run.log"
    if grep -E '(@panel/(App|Start|Orbit)|@panel/parts/(Apps|Start|Meter)|@services/TaskbarApps|Binding loop)' "$out/shell.log"; then exit 1; fi
    exit
fi

[[ $FURARCHY_QUIET == 1 && "$HOME" == "$OUT/user" && -S "$XDG_RUNTIME_DIR/wl-host" ]] || return 2
trap 'echo "Failed at line $LINENO: $BASH_COMMAND"' ERR
mouse="$ROOT/build/mouse/release/mouse"
cfg="$XDG_CONFIG_HOME/furarchy/shell/config.json"
# Keep the pointer seat alive between gestures so that clients get leave events.
"$mouse" hover 500 500 200 &
device=$!
trap 'kill "$device" 2>/dev/null || true; pkill -P $$ kitty 2>/dev/null || true' EXIT
sleep .35
eventually() {
    for _ in {1..50}; do
        if "$@"; then return 0; fi
        sleep .1
    done
    echo "Timed out waiting for $*"
    return 1
}
not() { ! "$@"; }
option() { den panel set "$@" >/dev/null; sleep .5; }
started() { hyprctl layers | grep -q 'namespace: furarchy-panel-start'; }
pins() { jq -e ".dock.pinnedApps | $1" "$cfg" >/dev/null; }
part() { qs -p "$SH" ipc call panels places | jq -r --arg id "$1" "[.[] | .parts[] | select(.id == \$id)][0] | .$2"; } # part ID x|y|width|height
# The middle of the nth entry of the dock's apps at rest, on whichever edge.
nth() {
    local x y w h; x=$(part apps x) y=$(part apps y) w=$(part apps width) h=$(part apps height)
    if ((w > h)); then echo "$((x + 54 * $1 + 27)) $((y + h / 2))"; else echo "$((x + w / 2)) $((y + 54 * $1 + 27))"; fi
}
middle() { echo "$(($(part "$1" x) + $(part "$1" width) / 2)) $(($(part "$1" y) + $(part "$1" height) / 2))"; }
clear_pointer() { "$mouse" hover 500 500 .1; sleep .7; }
windows() { [[ $(hyprctl -j clients | jq '[.[] | select(.class == "dock-live")] | length') == "$1" ]]; }
hidden() { hyprctl -j clients | jq -e 'any(.[]; .class == "dock-live" and .workspace.name == "special:minimised")' >/dev/null; }

eventually test "$(part apps width)" -gt 200
shot rest .3
# Sweep through the *middle* of successive entries. The last one stays clickable
# above the panel at rest, where only the wave can reach.
read -r ax ay < <(nth 0)
for i in 0 1 2; do
    x=$((ax + 54 * i))
    "$mouse" hover "$x" "$ay" .08
    grim -g '540,900 840x180' "$OUT/wave-$i.png"
done
"$mouse" click "$((ax + 108))" "$((ay - 60))"
eventually test -e "$OUT/started-c"
clear_pointer

# Dragging: along the pins, and out of the panel, which changes nothing.
"$mouse" drag "$ax" "$ay" "$((ax + 172))" "$ay"
eventually pins '.[3] == "dock-a"'
test ! -e "$OUT/started-a"
clear_pointer
"$mouse" drag "$((ax + 162))" "$ay" "$ax" 640
sleep .4
pins '.[3] == "dock-a"'
clear_pointer

# The start menu: search, pin, launch.
"$mouse" click $(middle start)
eventually started
shot start .5
wtype -k Tab
wtype "dock test f"
shot search .35
wtype -M ctrl -k p -m ctrl
eventually pins '.[-1] == "dock-f"'
wtype -k Return
eventually test -e "$OUT/started-f"
eventually not started
clear_pointer

# One icon for two windows; the other panel shows each with its title.
for n in 1 2; do kitty --config NONE --class dock-live --title "Window $n" sleep 90 >>"$OUT/kitty.log" 2>&1 & done
eventually windows 2
shot open 1
live=6 # after the six pins, past the divider
read -r lx ly < <(nth $live); lx=$((lx + 16))
active() { hyprctl -j activewindow | jq -r .title; }
before=$(active)
"$mouse" click "$lx" "$ly"
sleep .5; [[ $(active) != "$before" ]]
"$mouse" hover "$lx" "$ly" 1.2 & sleep 1
grim "$OUT/previews.png"; wait $!
clear_pointer
"$mouse" rclick "$lx" "$ly"
shot menu .7
"$mouse" click "$lx" "$((ly - 217))" # Move all to
shot places .5
"$mouse" click 500 500
sleep .6
"$mouse" rclick "$lx" "$ly"
sleep .7
"$mouse" click "$lx" "$((ly - 184))" # Hide all
all_hidden() { hyprctl -j clients | jq -e '[.[] | select(.class == "dock-live") | .workspace.name == "special:minimised"] | all' >/dev/null; }
eventually all_hidden
clear_pointer
"$mouse" click "$lx" "$ly"; sleep .5
"$mouse" click "$lx" "$ly"
eventually not hidden
before=$(active)
"$mouse" scroll "$lx" "$ly" 1; sleep .5
[[ $(active) != "$before" ]]
clear_pointer
# A click on a preview shows that window.
preview() { "$mouse" hover "$lx" "$ly" 1 & sleep .9; "$mouse" click "$((lx + $1))" "$((ly - 186))"; wait $!; sleep .4; active; clear_pointer; }
first=$(preview -77); second=$(preview 65)
[[ $first != "$second" ]]

# Only the windows of one place, and pins of its own.
option apps from workspace
hyprctl dispatch 'hl.dsp.focus({ workspace = 2 })' >/dev/null; sleep .8
[[ $(part apps width) == 324 ]] # six pins, no window here
option apps from all apps own 'dock-a;dock-b;dock-c'
hyprctl dispatch 'hl.dsp.focus({ workspace = 1 })' >/dev/null; sleep .8
read -r x y < <(nth 0)
"$mouse" drag "$x" "$y" "$((x + 64))" "$y"
own() { jq -e '.. | objects | select(.id? == "apps") | .set.own == "dock-b;dock-a;dock-c"' "$XDG_CONFIG_HOME/furarchy/panels.json" >/dev/null; }
eventually own
pins '.[3] == "dock-a"'
option apps own '' apps group spread
clear_pointer
shot spread .4
option apps group app

# Put away, and brought back.
option tasks minimise true
eventually test "$(part tasks width)" -gt 200
ty=$(($(part tasks y) + $(part tasks height) / 2)); tx=$(($(part tasks x) + 40))
"$mouse" click "$tx" "$ty"; sleep .5
if ! hidden; then "$mouse" click "$tx" "$ty"; fi
eventually hidden
shot away .5
"$mouse" click "$tx" "$ty"
eventually not hidden
clear_pointer

# Grouping, marks and many apps in little room, without restarting the shell.
option apps group window
shot each .4
option apps mark dots apps mono true
shot dots .4
option dock fit custom dock length 15
shot crowded .8
option dock fit content dock length 60 apps group app apps mark bar apps mono false

# On every edge, with the start menu beside it.
option small edge bottom
for edge in left right top; do
    option dock edge "$edge"
    sleep .8
    "$mouse" click $(middle start)
    eventually started
    shot "$edge" .6
    wtype -k Escape
    eventually not started
    clear_pointer
done
option small edge top
option dock edge bottom dock hide auto
clear_pointer
shot tucked .6
option dock hide always
for edge in bottom left; do option dock edge "$edge" dock design orbit; shot "orbit-$edge" 1.2; done
option dock edge bottom dock design floating
den set desktop:hologram false
shot plain .8
den set desktop:motion false
rm "$OUT/started-c"
"$mouse" click "$(nth 1 | cut -d' ' -f1)" "$(nth 1 | cut -d' ' -f2)"
eventually test -e "$OUT/started-c"
shot still .5
pkill -f 'class dock-live' || true
eventually windows 0
shot closed .5
echo 'Dock checks passed'
