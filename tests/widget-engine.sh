#!/usr/bin/env bash
# Interaction and lifecycle tests in the existing nested Hyprland harness.
# Pass a fresh output directory. Needs wtype, jq and a release build of Den.
if [[ -z ${INNER:-} ]]; then
    set -eu
    unset XDG_CONFIG_HOME XDG_STATE_HOME
    cd "$(dirname "$0")/.."
    out=$(realpath -m "${1:?pass a fresh output directory}")
    test ! -e "$out"
    mkdir -p "$out"
    cargo build --release --locked --manifest-path tests/mouse/Cargo.toml --target-dir build/mouse
    cp -a "${SHELL_DIR:-$PWD/shell}" "$out/shell"
    echo '{"startup":"none","voice":"off","theme":"furarchy-midnight"}' >"$out/settings.json"
    echo '{"overlay":{"compact":true},"policies":{"ai":1,"weeb":0},"updates":{"enableCheck":false}}' >"$out/config.json"
    SHELL_DIR="$out/shell" DESKTOP_JSON="$out/settings.json" SHELL_JSON="$out/config.json" \
        PART=run RUN='(set -e; source "$ROOT/tests/widget-engine.sh")' tests/shell.sh "$out"
    grep -q 'Widget engine checks passed' "$out/run.log"
    if grep -E 'WARN scene:.*(widgets/|menu/|CompactBar)|WARN qml: widgets|TypeError:|ReferenceError:|Binding loop' "$out/shell.log"; then exit 1; fi
    exit
fi
[[ $FURARCHY_QUIET == 1 && "$SHELL_DIR" == "$OUT/shell" && -n ${INNER:-} ]] || return 2
pointer=$ROOT/build/mouse/release/mouse
layout=$HOME/.config/furarchy/widgets.json
wait_layout() {
    for _ in {1..60}; do jq -e "$1" "$layout" >/dev/null && return 0; sleep .1; done
    echo "Failed layout check $1"
    cat "$layout"
    return 1
}
wait_probe() {
    for _ in {1..60}; do grep -Fq "probe $1" "$OUT/shell.log" && return 0; sleep .1; done
    echo "Missing probe $1"
    return 1
}

echo '[]' >"$layout"
dir=$(den widget fork score 'Widget probe')
sed -i '/^    id: root$/a\    Component.onCompleted: console.info("probe v1", entry.id, host.surface, opt("a"))' "$dir/Widget.qml"
den widget add widget-probe .5 .5 ""
den widget add widget-probe .8 .25 gamebar
den widget change widget-probe-2 a 3 widget-probe-2 pin true widget-probe-2 through true
wait_probe 'v1 widget-probe desktop'
wait_probe 'v1 widget-probe-2 gamebar'
shot pinned
"$pointer" click 908 578
"$pointer" click 908 578
wait_layout '.[0].set.a == 2 and .[1].set.a == 3'
# A clickable pin consumes only its own region. Over the very same point,
# enabling click-through lets the desktop instance receive the next click.
den widget change widget-probe-2 x 0.5 widget-probe-2 y 0.5 widget-probe-2 through false
sleep .6
"$pointer" click 908 578
wait_layout '.[0].set.a == 2 and .[1].set.a == 4'
den widget set widget-probe-2 through true
sleep .6
"$pointer" click 908 578
wait_layout '.[0].set.a == 3 and .[1].set.a == 4'
den widget change widget-probe-2 x 0.8 widget-probe-2 y 0.25 widget-probe-2 a 3 widget-probe a 2
sleep .6
# Exercise a plugin-contributed command and undo the entire multi-key edit.
"$pointer" rclick 925 517
shot actions
"$pointer" click 1009 589
wait_layout '.[0].set.home == "Away" and .[0].set.b == 2'
den widget undo
sleep .6
press furarchy:widgets
sleep .8
"$pointer" click 950 515
wtype -k Right -M shift -k Down -m shift
wait_layout '.[0].x > 0.5 and .[0].y > 0.509'
wtype -M ctrl -k z -m ctrl
wait_layout '.[0].x == 0.5 and .[0].y == 0.5 and .[0].set.a == 2'
wtype -k Return
shot options
key Escape
sleep .4
# Tidy must preserve locked rectangles.
den widget set widget-probe locked true
sleep .5
wtype -M ctrl -k f -m ctrl
sleep .5
wtype -d 60 'widget probe'
wtype -k Return
wait_layout 'length == 3 and .[2].id == "widget-probe-3" and (.[2].x != 0.5 or .[2].y != 0.5)'
sleep .5
"$pointer" click 756 989
wait_layout '.[0].x == 0.5 and .[0].y == 0.5 and (.[2].x < 0.25 or .[2].x > 0.75)'
den widget remove widget-probe-3
press furarchy:widgets
sleep .6
ui overlay toggle
shot compact
key Right
wait_probe 'v1 widget-probe-2 compact 3'
shot compact-score
# The two Game Bar presentations and the desktop share the file watcher.
sed -i 's/probe v1/probe v2/' "$dir/Widget.qml"
wait_probe 'v2 widget-probe desktop 2'
wait_probe 'v2 widget-probe-2 gamebar 3'
wait_probe 'v2 widget-probe-2 compact 3'
den widget refresh
sleep .5
key Left; sleep .4; key Left
shot compact-library
"$pointer" click 871 187
wtype -d 60 'widget probe'
wtype -k Return
wait_layout 'length == 3 and .[2].id == "widget-probe-3" and .[2].screen == "gamebar"'
wait_probe 'v2 widget-probe-3 compact 0'
ui overlay toggle
sleep .8
den set shell:overlay.compact false
sleep .8
ui overlay toggle
shot spread
"$pointer" rclick 340 220
shot spread-library
wtype -d 60 'widget probe'
wtype -k Return
wait_layout 'length == 4 and .[3].screen == "gamebar" and .[1].set.a == 3'
echo 'Widget engine checks passed'
