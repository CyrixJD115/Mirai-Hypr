#!/usr/bin/env bash
# The panels in an isolated desktop, with a real pointer and through Den.
# After building Den, run tests/panels.sh build/test-panels.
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
    cat >"$out/panels.json" <<'J'
{"main":"","panels":[
 {"id":"bar","name":"Bar","screens":[],"set":{"edge":"top"},"parts":[
  {"id":"left","kind":"left","set":{}},{"id":"title","kind":"title","set":{}},{"id":"s1","kind":"space","set":{}},
  {"id":"workspaces","kind":"workspaces","set":{}},{"id":"clock","kind":"clock","set":{"frame":"shared"}},
  {"id":"s2","kind":"space","set":{}},{"id":"tray","kind":"tray","set":{}},{"id":"right","kind":"right","set":{}}]},
 {"id":"dock","name":"Dock","screens":[],"set":{"edge":"bottom","fit":"content","design":"floating","thick":62,"icon":44,"magnify":0.45,"hide":"dodge","gap":0},"parts":[
  {"id":"start","kind":"start","set":{}},{"id":"apps","kind":"apps","set":{}},{"id":"cpu","kind":"meter","set":{}}]}]}
J
    unset AUDIO
    SHELL_JSON="$out/config.json" DESKTOP_JSON="$out/settings.json" PANELS_JSON="$out/panels.json" \
        PART=run RUN='(set -e; source "$ROOT/tests/panels.sh")' tests/shell.sh "$out"
    grep -q 'Panel checks passed' "$out/run.log"
    if grep -E '@panel/.*(Error|loop|not a type|not found)|panel part|TypeError:|ReferenceError:|Binding loop' "$out/shell.log"; then exit 1; fi
    exit
fi

[[ $FURARCHY_QUIET == 1 && -S "$XDG_RUNTIME_DIR/wl-host" ]] || return 2
set -E
trap 'echo "Failed at line $LINENO: $BASH_COMMAND"' ERR
mouse="$ROOT/build/mouse/release/mouse"
"$mouse" hover 500 600 300 &
device=$!
panels() { qs -p "$SH" ipc call panels "$@"; }
# A value of one panel on the only screen: get dock .shown
get() { panels places | jq -e --arg p "$1@" "to_entries[] | select(.key | startswith(\$p)) | .value | $2"; }
place() { get "$1" ".parts[] | select(.id == \"$2\") | $3"; }
kinds() { get "$1" '[.parts[].id] | join(" ")' | tr -d '"'; }
shown() { get "$1" .shown || true; }
top() { hyprctl clients -j | jq '[.[] | select(.class == "kitty") | .at[1]] | min'; }
go() { hyprctl dispatch "hl.dsp.focus({ workspace = $1 })" >/dev/null; }
eventually() { for _ in {1..40}; do if "$@" 2>/dev/null; then return 0; fi; sleep .1; done; echo "Timed out waiting for $*"; return 1; }
is() { [[ $("${@:2}") == "$1" ]]; }
# There is one pointer, and it stays where it was last.
aside() { "$mouse" hover 500 600 .1; }
# Nothing lies over anything else.
apart() { get "$1" '.parts | sort_by(.x) as $p | [range(1; $p | length) | $p[.].x >= $p[. - 1].x + $p[. - 1].width - 1] | all' >/dev/null; }

echo "what is between two free spaces is in the middle"
kinds bar; kinds dock; apart bar; apart dock; shot usual .5
eval "$(place bar workspaces '"x=\(.x) w=\(.width)"' | tr -d '"')"
(( x + w / 2 >= 957 && x + w / 2 <= 963 ))

echo "it hides from windows, and comes when it is asked for"
is true shown dock
kitty -e sleep 200 & eventually is false shown dock; sleep .6; shot window .3
"$mouse" hover 960 1079 1.2 & eventually is true shown dock; wait $! || true; aside
eventually is false shown dock
go 5; eventually is true shown dock; go 1; eventually is false shown dock

echo "icons grow under the pointer, and nothing else moves"
den panel set dock hide always; sleep 1
rest=$(get dock .width); bar=$(place bar clock .x)
ax=$(place dock apps '.x + .width / 2 | floor')
"$mouse" hover "$ax" 1040 1.5 & sleep .9; (( $(get dock .width) > rest )); shot wave .1; wait $! || true; aside
[[ $(place bar clock .x) == "$bar" ]]; eventually is "$rest" get dock .width

echo "every option shows, and goes back one step at a time"
den panel set bar thick 56; eventually is 56 get bar .height; [[ $(top) -gt 56 ]]
den panel set bar thick 60; eventually is 60 get bar .height
den panel undo; eventually is 56 get bar .height
den panel undo; eventually is 40 get bar .height
den panel set bar hide auto; eventually is false shown bar; eventually test "$(top)" -lt 20
den panel undo; eventually is true shown bar

echo "shapes and edges"
for design in floating plain islands bare hug; do den panel set bar design $design; sleep 1; apart bar; shot "bar-$design" .2; done
den panel set bar edge bottom; sleep 1; (( $(get bar .y) > 900 )); shot bottom .2
for edge in left right; do den panel set bar edge $edge; sleep 1.2; (( $(get bar .height) > 900 && $(get bar .width) < 60 )); shot "$edge" .2; done
den panel set bar edge top; sleep .8

echo "when there is no room, what matters least goes"
den panel set bar fit custom; den panel set bar length 26; sleep 1; apart bar; shot short .2
[[ $(kinds bar) == *workspaces* && $(get bar '.left | length') -gt 0 ]]
den panel set bar length 100; sleep 1; [[ $(get bar '.left | length') == 0 ]]

echo "parts come, go and move"
den panel part bar clock; sleep 1; [[ $(kinds bar) == *clock-2* ]]
den panel move clock-2 dock 0; sleep 1.2; [[ $(kinds bar) != *clock-2* && $(kinds dock) == clock-2* ]]; shot moved .2
den panel remove clock-2; sleep 1; [[ $(kinds dock) != *clock-2* ]]
if den panel remove left 2>/dev/null; then echo "took away the last way to a sidebar"; false; fi

echo "a second panel, on this screen only"
den panel copy dock; sleep 1; [[ $(panels places | jq length) == 3 ]]
den panel undo; sleep 1; [[ $(panels places | jq length) == 2 ]]

echo "several screens: what leaves two of them at once leaves both"
for i in 1 2; do hyprctl output create headless "SIDE$i" >/dev/null; hyprctl eval "hl.monitor({ output = \"SIDE$i\", mode = \"1920x1080@60\", position = \"$((1920 * i))x0\", scale = 1 })" >/dev/null; done
on() { panels places | jq -r --arg p "$1@" '[keys[] | select(startswith($p)) | split("@")[1]] | sort | join(" ")'; }
eventually is "SIDE1 SIDE2 WAYLAND-1" on bar
den panel set bar where main; eventually is SIDE1 on bar # of three alike, the one in the middle
den panel set bar where others; eventually is "SIDE2 WAYLAND-1" on bar
den panel set bar where all; eventually is "SIDE1 SIDE2 WAYLAND-1" on bar
for i in 1 2; do hyprctl output remove "SIDE$i" >/dev/null; done; eventually is WAYLAND-1 on bar

echo "a broken file changes nothing"
file="$HOME/.config/furarchy/panels.json"; cp "$file" "$OUT/kept.json"
echo '{"panels": [' >"$file"; sleep .8; [[ $(kinds bar) == *workspaces* ]]
cp "$OUT/kept.json" "$file"; sleep .8; [[ $(kinds bar) == *workspaces* ]]

kill "$device" 2>/dev/null || true
echo "Panel checks passed"
