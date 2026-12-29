#!/usr/bin/env bash
# Arranges the bar with a real pointer in an isolated desktop, and through Den.
# After building Den, run tests/bar.sh build/test-bar.
if [[ -z ${INNER:-} ]]; then
    set -eu
    cd "$(dirname "$0")/.."
    out=$(realpath -m "${1:?pass a fresh output directory}")
    test ! -e "$out"
    test -x apps/target/release/den
    cargo build --release --locked --manifest-path tests/mouse/Cargo.toml --target-dir build/mouse
    mkdir -p "$out"
    echo '{"startup":"none","voice":"off","hologram":true}' >"$out/settings.json"
    echo '{"policies":{"ai":1,"weeb":0},"island":{"enable":false},"updates":{"enableCheck":false}}' >"$out/config.json"
    unset AUDIO
    SHELL_JSON="$out/config.json" DESKTOP_JSON="$out/settings.json" \
        PART=run RUN='(set -e; source "$ROOT/tests/bar.sh")' tests/shell.sh "$out"
    grep -q 'Bar checks passed' "$out/run.log"
    if grep -E '(@modules/ii/(bar|verticalBar|sidebar)|@services/BarLayout).*(Error|loop)|TypeError:|ReferenceError:|Binding loop' "$out/shell.log"; then exit 1; fi
    exit
fi

[[ $FURARCHY_QUIET == 1 && -S "$XDG_RUNTIME_DIR/wl-host" ]] || return 2
trap 'echo "Failed at line $LINENO: $BASH_COMMAND"' ERR
mouse="$ROOT/build/mouse/release/mouse"
"$mouse" hover 500 600 170 &
device=$!
bar() { qs -p "$SH" ipc call bar "$@"; }
# Where a part is: its middle along the bar.
at() { bar parts | jq -e --arg n "$1" '.[] | select(.name == $n) | (.start + .end) / 2 | floor'; }
order() { bar parts | jq -r 'sort_by(.start) | map(.name) | join(" ")'; }
layout() { den get shell:bar.layout | tr -d '\n '; }
has() { [[ "$1" == *"$2"* ]] || { echo "expected '$2' in: $1"; return 1; }; }
lacks() { [[ "$1" != *"$2"* ]] || { echo "did not expect '$2' in: $1"; return 1; }; }

echo "usual: $(order)"; has "$(order)" "resources"; has "$(order)" "workspaces clock"
shot usual .5
bar edit; shot editing 1.5

echo "drag the clock to the end"
"$mouse" drag "$(at clock)" 20 1700 20; sleep .8
order; [[ $(at clock) -gt 1300 ]]; shot dragged .5
echo "drag the load before the window's name"
"$mouse" drag "$(at resources)" 20 130 20; sleep .8
order; [[ $(at resources) -lt 500 ]]
echo "nothing changes when it is dropped on itself"
before=$(order); x=$(at workspaces); "$mouse" drag "$x" 20 $((x + 4)) 20; sleep .8; [[ $(order) == "$before" ]]
bar edit; sleep .5; shot arranged .5

echo "Den and agents"
den set shell:bar.layout "clock | workspaces | media, space, tray"; sleep 1
order; has "$(order)" "clock"; [[ $(at clock) -lt 700 ]]
if den set shell:bar.layout "clock | fox | tray" 2>/dev/null; then echo "took a part that is none"; false; fi
den set shell:bar.showClock false; sleep .8; lacks "$(order)" clock
den set shell:bar.showClock true; sleep .8; has "$(order)" clock
den set shell:bar.thickness 56; sleep .8; shot thick .5
den set shell:bar.thickness 40

echo "the sidebars swap"
den set shell:bar.swapSides true; sleep .8
press quickshell:sidebarLeftToggle; shot swapped 2
hyprctl layers -j | jq -e '[.. | objects | select(.namespace? == "quickshell:sidebarLeft")][0].x > 900' >/dev/null
press quickshell:sidebarLeftToggle; sleep .8
press quickshell:sidebarRightToggle; shot swapped-right 2
hyprctl layers -j | jq -e '[.. | objects | select(.namespace? == "quickshell:sidebarRight")][0].x < 100' >/dev/null
press quickshell:sidebarRightToggle
den set shell:bar.swapSides false

echo "vertical"
den set shell:bar.vertical true; sleep 1.5; shot vertical .5
bar edit; shot vertical-editing 1.5
y=$(at workspaces); c=$(at clock); "$mouse" drag 23 "$c" 23 1000; sleep .8; [[ $(at clock) -gt $y ]]; order
bar edit
den set shell:bar.vertical false; den set shell:bar.bottom true; sleep 1.5; bar edit; shot bottom 1.5
kill "$device" 2>/dev/null || true
echo "Bar checks passed"
