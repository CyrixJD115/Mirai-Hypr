#!/bin/bash
# Exercise Den in the private 1920×1080 desktop from tests/shell.sh.
# Usage from the repo root, with a fresh output folder:
# bash apps/den/tests/appearance.sh build/den-appearance
set -eu
if [ "${1:-}" != --inside ]; then
    cd "$(dirname "$0")/../../.."
    out=$(realpath -m "${1:?pass a new output folder}")
    cargo build --release --locked --manifest-path apps/Cargo.toml -p den
    cargo build --release --locked --manifest-path tests/mouse/Cargo.toml --target-dir build/mouse
    test ! -e "$out"
    mkdir -p "$out"
    # Exercise the same literal symlink path for launch and IPC.
    ln -s "$(realpath "${SHELL_DIR:-$PWD/shell}")" "$out/shell"
    echo '{"startup":"none","voice":"off","theme":"furarchy-midnight","holoDuration":840}' >"$out/settings.json"
    SHELL_DIR="$out/shell" DESKTOP_JSON="$out/settings.json" PART=run \
        RUN='ROOT="$ROOT" bash "$ROOT/apps/den/tests/appearance.sh" --inside' \
        timeout 130 tests/shell.sh "$out"
    grep -q 'Den checks passed' "$out/run.log"
    exit
fi

test "${INNER:-}" = 1 && test "${FURARCHY_QUIET:-}" = 1 || exit 2
den="$ROOT/apps/target/release/den"
pointer="$ROOT/build/mouse/release/mouse"
click() { "$pointer" click "$@"; }
shot() { sleep "${2:-.4}"; grim "$OUT/$1.png"; }
"$den" legacy Hologram >"$OUT/den.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
for i in {1..100}; do
    hyprctl -j clients | jq -e 'any(.[]; .class == "den" and .at == [360,150] and .size == [1200,820])' >/dev/null && break
    sleep .1
done
kill -0 "$pid"
shot hologram 2
for effect in unfold scan sweep fade; do
    "$den" set desktop:holoReveal "$effect"
    sleep 1.2
    click 1434 302
    shot "$effect" .80
    sleep .5
done
"$den" set desktop:motion false
shot still 1.3
click 461 654   # Sounds is below Performance
shot sounds
click 1385 586   # Panel close
click 1385 754   # Hover, even though the group is off
sleep .5
grep -q 'sound: panel-close' "$OUT/shell.log"
grep -q 'sound: hover' "$OUT/shell.log"
click 462 459
shot animations
"$den" preview >>"$OUT/den.log" 2>&1 &
preview=$!
shot window 1.2
hyprctl -j clients | jq -e 'any(.[]; .title == "Den · Window preview")'
wait "$preview"
# From modern to futuristic, and the row that says so.
click 462 426
for at in 0 12 25 38 50 75; do
    "$den" set desktop:holoStyle "$at"
    shot "style-$at" 1.6
done
"$den" set desktop:styleType modern
"$den" set desktop:holoStyle futuristic
"$den" get desktop:holoStyle | grep -q 100
"$den" get desktop:hologram | grep -q true
shot style-letters 1.6
hyprctl dispatch 'hl.dsp.window.resize({x = 860, y = 580, relative = false})'
shot compact
kill -0 "$pid"
echo 'Den checks passed'
