#!/usr/bin/env bash
# The island, the quick region selector and Pawprint's recorder together, in tests/shell.sh's private Hyprland.
# usage: tests/pawprint-shell.sh <fresh output dir>
if [[ -z ${INNER:-} ]]; then
    set -eu
    cd "$(dirname "$0")/.."
    out=$(realpath -m "${1:?pass a fresh output directory}")
    test ! -e "$out"
    mkdir -p "$out/bin"
    paw=${PAWPRINT:-$PWD/apps/target/debug/examples/paw}
    test -x "$paw" || nice cargo build --offline --manifest-path apps/Cargo.toml -p paw-core --example paw
    cargo build --release --locked --manifest-path tests/mouse/Cargo.toml --target-dir build/mouse
    # The engine without its windows. What would open one is written down.
    printf '#!/bin/sh\ncase "$1" in open) cat > "$OUT/edited.png"; exit;; esac\nprintf "%%s\\n" "$*" >> "$OUT/asked"; exec %q "$@"\n' "$paw" > "$out/bin/pawprint"
    printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "$OUT/told"\n' > "$out/bin/notify-send"
    chmod +x "$out/bin/"*
    echo '{"island":{"enable":true,"replaceBarMiddle":false,"screens":"all"},"updates":{"enableCheck":false},"screenRecord":{"savePath":"'"$out"'/films"},"regionSelector":{"targetRegions":{"content":false}}}' > "$out/config.json"
    echo '{"startup":"none","theme":"mirai","hologram":true}' > "$out/settings.json"
    PATH="$out/bin:$PATH" PAWPRINT="$paw" DEN_DIR="$out/bin" DESKTOP_JSON="$out/settings.json" SHELL_JSON="$out/config.json" \
        PART=run RUN='(set -e; source "$ROOT/tests/pawprint-shell.sh")' tests/shell.sh "$out" || { cat "$out/run.log"; exit 1; }
    grep -q 'Pawprint and the shell agree' "$out/run.log"
    if grep -E 'WARN scene:.*(island/|regionSelector/|core/Paw|core/Live|panel/parts/Buttons)|TypeError:|ReferenceError:|Binding loop' "$out/shell.log"; then exit 1; fi
    exit
fi
[[ ${PART:-} == run && ${FURARCHY_QUIET:-} == 1 && -S "$XDG_RUNTIME_DIR/wl-host" ]] || return 2
mouse=$ROOT/build/mouse/release/mouse
until_true() { for _ in $(seq 80); do if eval "$1"; then return 0; fi; sleep .1; done; echo "never: $1"; return 1; }
note=$XDG_RUNTIME_DIR/pawprint/film.json
layers() { hyprctl layers | grep -c "namespace: $1" || true; }

# What the shell says is seen of its panels, and what the engine makes of it.
qs -p "$SH" ipc call seen places | tee "$OUT/places.json" | jq -e 'length > 1 and all(.[]; has("namespace") and has("width"))' > /dev/null
"$PAWPRINT" things > "$OUT/things.json"
jq -e '[.things[] | select(.sort == "panel" and .title == "Island")] | length == 0 or (.[0].place.w < 700 and .[0].place.h < 200)' "$OUT/things.json" > /dev/null

# A film begun elsewhere is seen by the island, held and ended by it.
pawprint record area "300,300 400x300" --sound none --no-window > "$OUT/first"
shot rolling 2.6
pawprint record pause > /dev/null; shot held 1.2
[[ $(jq .paused "$note") == true ]]
pawprint record pause > /dev/null
press furarchy:island; shot board 1
press furarchy:island; sleep .3; press furarchy:island; sleep .5
pawprint record stop --no-window > /dev/null
until_true '[[ ! -e $note ]]'
shot over 1.5
pawprint screen --delay 4 --no-window --copy > /dev/null & shot waiting 1.6; pawprint cancel

# The quick selector: Edit (the right button) opens Pawprint with the cut-out, Record uses its recorder.
hyprctl dispatch "hl.dsp.exec_cmd('kitty -o confirm_os_window_close=0 sleep 90')" > /dev/null; sleep 1.5
ui region screenshot; until_true '[[ $(layers quickshell:regionSelector) -gt 0 ]]'; sleep .8
"$mouse" hover 900 600 .3; "$mouse" rclick 900 600
until_true '[[ $(magick identify -format "%w" "$OUT/edited.png" 2> /dev/null) -gt 1500 ]]'
ui region record; until_true '[[ $(layers quickshell:regionSelector) -gt 0 ]]'; sleep .8
"$mouse" drag 500 300 900 600
until_true '[[ -e $note ]]'; sleep 1
jq -e '.what.place == {x: 500, y: 300, w: 400, h: 300}' "$note" > /dev/null || { cat "$note"; false; }
shot filming 1
ui region record # the same keys end it
until_true '[[ ! -e $note ]]'
until_true '[[ $(layers quickshell:regionSelector) == 0 ]]'
[[ $(ls "$OUT"/films/*.mp4 | wc -l) == 2 ]]
[[ $(ffprobe -v error -show_entries stream=width,height -of csv=p=0 "$(ls "$OUT"/films/*.mp4 | tail -1)") == 400,300 ]]
echo 'Pawprint and the shell agree'
