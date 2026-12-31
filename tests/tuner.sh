#!/bin/bash
# Run after building Den in release mode. All changes go to the private
# desktop in tests/shell.sh. Usage: tests/tuner.sh build/test-tuner
set -euo pipefail
if [[ ${1:-} != --inside ]]; then
    cd "$(dirname "$0")/.."
    out=$(realpath -m "${1:?pass a new output directory}")
    test -x apps/target/release/den
    cargo build --release --locked --manifest-path tests/mouse/Cargo.toml --target-dir build/mouse
    mkdir -m700 "$out"
    cp -a "${SHELL_DIR:-$PWD/shell}/." "$out/shell"
    # Check rates seen by the running QML bindings, including reloads of
    # tuner.json. Keep this probe out of the desktop's public IPC.
    sed -i '/^ShellRoot {/r /dev/stdin' "$out/shell/shell.qml" <<'QML'
    IpcHandler {
        target: "probe"
        function rates(): string {
            return JSON.stringify([Motion.fps, Motion.panelFps, Motion.wallFps, Motion.plain, Motion.allowed])
        }
    }
QML
    echo '{"startup":"none","voice":"off","motionBattery":"same","theme":"furarchy-midnight","tunerEvery":0.5}' >"$out/desktop.json"
    XDG_DATA_HOME="$HOME/.local/share" XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" \
        SHELL_DIR="$out/shell" DESKTOP_JSON="$out/desktop.json" PART=run \
        RUN='ROOT="$ROOT" bash "$ROOT/tests/tuner.sh" --inside' \
        timeout 150 tests/shell.sh "$out"
    grep -q 'Tuner checks passed' "$out/run.log"
    exit
fi

[[ $INNER == 1 && $FURARCHY_QUIET == 1 && $FURARCHY_SHELL == "$OUT/shell" ]]
for sub in .config/furarchy .config/hypr .local/share/furarchy/hypr-plugins; do
    [[ "$HOME/$sub" -ef "$OUT/home/$sub" ]] || exit 2
done
den="$ROOT/apps/target/release/den"
click() { "$ROOT/build/mouse/release/mouse" click "$@"; }
rates() { qs -p "$FURARCHY_SHELL" ipc call probe rates; }
expect_rates() {
    local seen
    for _ in {1..50}; do
        seen=$(rates)
        if [[ $seen == "$1" ]]; then echo "Shell rates $seen"; return 0; fi
        sleep .15
    done
    echo "Expected $1, saw $seen"
    "$den" tuner --json
    return 1
}

"$den" plugin build vortex
"$den" plugin on vortex
hyprctl reload >/dev/null
sleep .4
hyprctl configerrors | tee "$OUT/configerrors.log"
test -z "$(tr -d '[:space:]' < "$OUT/configerrors.log")"
"$den" set hypr:plugin:vortex:fps 0
"$den" set hypr:plugin:vortex:open_style 7
"$den" set hypr:plugin:vortex:close_style 7
if "$den" set desktop:tunerCurve '[[40,90],[40,10]]' 2>"$OUT/invalid.log" || "$den" set desktop:fpsLimit 0 2>>"$OUT/invalid.log"; then
    echo "Accepted invalid curve or frame limit"
    exit 1
fi

# Flat curves give deterministic results at any real load.
"$den" set desktop:fpsLimit 40
"$den" set desktop:tunerFloor 8
"$den" set desktop:tunerCurve '[[0,50]]'
expect_rates '[15,20,12,false,true]'
"$den" tuner --json | jq -e '.on and .now.load >= 0 and .now.load <= 100 and .levels.app_fps == 20'
hyprctl vortex | tee "$OUT/vortex.txt"
grep -q 'tuned to 50%' "$OUT/vortex.txt"
grep -q '40 fps max, 8 fps floor' "$OUT/vortex.txt"

"$den" set desktop:tunerWallpaper never
"$den" set desktop:tunerCurveWidgets '[[0,40]]'
"$den" set desktop:tunerWidgets own
"$den" set desktop:tunerCurve '[[0,10]]'
expect_rates '[12,8,24,true,true]'
"$den" set desktop:tunerStill 45
expect_rates '[0,0,24,true,false]'
"$den" set desktop:tuner false
expect_rates '[30,40,24,false,true]'
for _ in {1..30}; do
    if jq -e '.app_fps == 40' "$XDG_RUNTIME_DIR/furarchy/tuner.json" >/dev/null; then break; fi
    sleep .1
done
"$den" tuner --json | jq -e '(.on | not) and .levels.app_fps == 40'
echo 'Cap, floor, shared curve, independent curves, pause and disable passed'

for name in fpsLimit tunerFloor tunerCurve tunerWidgets tunerWallpaper tunerStill tuner; do
    "$den" reset "desktop:$name"
done
"$den" legacy Animations >"$OUT/den.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
for _ in {1..100}; do
    if hyprctl -j clients | jq -e 'any(.[]; .class == "den" and .size == [1200,820])' >/dev/null; then break; fi
    sleep .1
done
sleep 2
read -r x y < <(hyprctl -j clients | jq -r '.[] | select(.class=="den") | .at | @tsv')
# First row, Particles for opening and Iris for closing.
click "$((x+527))" "$((y+684))"
click "$((x+1068))" "$((y+684))"
for i in {1..8}; do
    sleep .35
    grim -g "$x,$y 1200x820" "$OUT/effects-$i.png"
done
test "$("$den" get hypr:plugin:vortex:open_style)" = 8
test "$("$den" get hypr:plugin:vortex:close_style)" = 10
python3 -I - "$OUT" <<'PY'
from pathlib import Path
from PIL import Image, ImageChops
import sys

def preview(path):
    with Image.open(path) as image:
        return image.convert("RGB").crop((340, 300, 680, 410))

frames = list(map(preview, sorted(Path(sys.argv[1]).glob("effects-*.png"))))
diff = [ImageChops.difference(a, b).convert("L") for a, b in zip(frames, frames[1:])]
assert sum(sum(d.histogram()[12:]) > 400 for d in diff) >= 2, "Vortex preview is static"
PY
click "$((x+97))" "$((y+470))"
sleep 2
grim -g "$x,$y 1200x820" "$OUT/performance.png"
# Add a point between the 40 and 70 percent anchors, drag it to (60,75),
# and remove it. This exercises hit testing as well as the saved curve.
settings="$HOME/.config/furarchy/hypr-shell.json"
"$ROOT/build/mouse/release/mouse" drag "$((x+758))" "$((y+444))" "$((x+798))" "$((y+464))"
sleep .5
jq -e '.tunerCurve | length == 6 and (.[2][0] | . >= 59 and . <= 61) and (.[2][1] | . >= 73 and . <= 77)' "$settings"
"$ROOT/build/mouse/release/mouse" rclick "$((x+798))" "$((y+464))"
sleep .5
jq -e '.tunerCurve | length == 5 and .[2] == [70,50]' "$settings"
kill -0 "$pid"
test -z "$(hyprctl configerrors | tr -d '[:space:]')"
# The sandbox intentionally has no PipeWire socket.
if grep -E 'TypeError:|ReferenceError:|Binding loop|ERROR' "$OUT/shell.log" | grep -v 'quickshell.service.pipewire.loop:'; then exit 1; fi
echo 'Tuner checks passed'
