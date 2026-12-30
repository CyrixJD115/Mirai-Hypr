#!/usr/bin/env bash
# The views of a panel: window pictures, the map, racks and the timeline, with a real pointer.
# After building Den, run tests/panels-views.sh build/test-panels-views.
if [[ -z ${INNER:-} ]]; then
    set -eu
    cd "$(dirname "$0")/.."
    out=$(realpath -m "${1:?pass a fresh output directory}")
    test ! -e "$out"
    test -x apps/target/release/den
    cargo build --release --locked --manifest-path tests/mouse/Cargo.toml --target-dir build/mouse
    mkdir -p "$out/bin"
    echo '{"startup":"none","voice":"off","hologram":true}' >"$out/settings.json"
    echo '{"policies":{"ai":1,"weeb":0},"island":{"enable":false},"updates":{"enableCheck":false}}' >"$out/config.json"
    cat >"$out/panels.json" <<'J'
{"main":"","panels":[
 {"id":"up","name":"Up","screens":[],"set":{"edge":"top","thick":64},"parts":[
  {"id":"windows","kind":"windows","set":{"peek":false}},{"id":"s1","kind":"space","set":{}},{"id":"racks","kind":"racks","set":{"every":1}}]},
 {"id":"down","name":"Down","screens":[],"set":{"edge":"bottom","thick":64},"parts":[
  {"id":"map","kind":"map","set":{}},{"id":"s2","kind":"space","set":{}},{"id":"timeline","kind":"timeline","set":{}}]}]}
J
    # Each look of the racks at what apps take is one run of awk.
    printf '#!/bin/sh\ncase "$*" in *owners=*) echo look >>"%s/looks" ;; esac\nexec /usr/bin/awk "$@"\n' "$out" >"$out/bin/awk"
    chmod +x "$out/bin/awk"
    unset AUDIO
    PATH="$out/bin:$PATH" SHELL_JSON="$out/config.json" DESKTOP_JSON="$out/settings.json" PANELS_JSON="$out/panels.json" \
        PART=run RUN='(set -e; source "$ROOT/tests/panels-views.sh")' tests/shell.sh "$out"
    grep -q 'View checks passed' "$out/run.log"
    if grep -E '@panel/.*(Error|loop|not a type|not found|FINAL)|panel part|TypeError:|ReferenceError:|Binding loop' "$out/shell.log"; then exit 1; fi
    exit
fi

[[ $FURARCHY_QUIET == 1 && -S "$XDG_RUNTIME_DIR/wl-host" ]] || return 2
set -E
trap 'echo "Failed at line $LINENO: $BASH_COMMAND"' ERR
mouse="$ROOT/build/mouse/release/mouse"
"$mouse" hover 960 540 300 &
device=$!
eventually() { for _ in {1..50}; do if "$@" 2>/dev/null; then return 0; fi; sleep .1; done; echo "Timed out waiting for $*"; return 1; }
is() { [[ $("${@:2}") == "$1" ]]; }
go() { hyprctl dispatch "hl.dsp.focus({ workspace = $1 })" >/dev/null; }
now() { hyprctl activeworkspace -j | jq .id; }
active() { hyprctl activewindow -j | jq -r .class; }
where() { hyprctl clients -j | jq -r --arg c "$1" '.[] | select(.class == $c) | .workspace.id'; }
win() { go "$1"; hyprctl dispatch "hl.dsp.exec_cmd('kitty -o confirm_os_window_close=0 --class $2 ${3:-sleep 300}')" >/dev/null; eventually is "$1" where "$2"; }
# "x y" of a place along a part, in per cent.
at() { qs -p "$SH" ipc call panels places | jq -r --arg id "$1" --argjson k "$2" '[.[].parts[] | select(.id == $id)][0] | "\(.x + .width * $k / 100 | floor) \(.y + .height / 2 | floor)"'; }
long() { qs -p "$SH" ipc call panels places | jq -r --arg id "$1" '[.[].parts[] | select(.id == $id)][0].width'; }
aside() { "$mouse" hover 960 540 .1; }
looks() { wc -l <"$OUT/looks"; }

echo "nothing open: no pictures and no racks"
sleep 1; is null long windows; is null long racks; [[ ! -e "$OUT/looks" ]]

win 1 firefox; win 2 org.kde.dolphin; go 3; sleep 1.5; shot usual .2

echo "window pictures: click, wheel, drag"
"$mouse" click $(at windows 27); eventually is firefox active; is 1 now
"$mouse" click $(at windows 80); eventually is org.kde.dolphin active; is 2 now
"$mouse" scroll $(at windows 27) -1; eventually is firefox active
"$mouse" scroll $(at windows 27) 1; eventually is org.kde.dolphin active; aside; sleep .8
"$mouse" drag $(at windows 27) $(at windows 80); eventually is 2 where firefox; aside; sleep 1; shot together .1
read -r x y <<<"$(at windows 40)"; read -r ex _ <<<"$(at windows 100)"
"$mouse" drag "$x" "$y" $((ex + 24)) "$y"; aside; sleep 1.2
[[ $(where firefox)$(where org.kde.dolphin) == *2* && $(where firefox) != "$(where org.kde.dolphin)" ]] # one went to a free one

echo "a window let go beside the panel stays"
was=$(where firefox)
"$mouse" drag $(at windows 27) 960 540; sleep .6; [[ $(where firefox) == "$was" ]]
hyprctl clients -j | jq -r '.[].address' | while read -r a; do hyprctl dispatch "hl.dsp.window.move({ workspace = 1, follow = false, window = \"address:$a\" })" >/dev/null; done
eventually is 1 where firefox; go 1; sleep 1

echo "map: click, drag, wheel"
"$mouse" click $(at map 62); eventually is 3 now
"$mouse" click $(at map 12); eventually is 1 now; aside; sleep .8
"$mouse" drag $(at map 5) $(at map 87); aside; sleep 1
[[ $(where firefox)$(where org.kde.dolphin) == *4* ]]; shot map .1
"$mouse" scroll $(at map 40) 1; eventually is 2 now; aside

echo "racks: only looks while it is seen"
eventually test -s "$OUT/looks"
a=$(looks); sleep 3; (( $(looks) > a ))
go 1; class=$(hyprctl clients -j | jq -r '[.[] | select(.workspace.id == 1)][0].class')
hyprctl dispatch "hl.dsp.focus({ window = 'class:$class' })" >/dev/null
hyprctl dispatch "hl.dsp.window.fullscreen({ mode = 'fullscreen' })" >/dev/null; sleep 1.5
a=$(looks); sleep 3; (( $(looks) <= a + 1 ))
hyprctl dispatch "hl.dsp.window.fullscreen({ mode = 'fullscreen' })" >/dev/null; sleep 1.5; (( $(looks) > a ))
"$mouse" hover $(at racks 30) 1.4 & sleep 1.1; shot rack .1; wait $! || true; aside

echo "timeline: what it knows of a moment"
notify-send -a Den "Someone pounced" "Again"
sleep 1; read -r x y <<<"$(at timeline 0)"
now_at=$(( x + $(date '+%-H * 60 + %-M') * $(long timeline) / 1440 ))
"$mouse" hover "$now_at" "$y" 1.4 & sleep 1.1; shot day .1; wait $! || true; aside

echo "middle click closes"
n=$(hyprctl clients -j | jq length); count() { hyprctl clients -j | jq length; }
"$mouse" mclick $(at windows 27); eventually is $((n - 1)) count; aside

echo "every edge, thin and thick"
for edge in left right bottom top; do for thick in 24 128; do
    den panel set up edge "$edge" >/dev/null; den panel set up thick "$thick" >/dev/null; sleep 1.2; shot "$edge-$thick" .1
    [[ $(long windows) != null && $(long racks) != null ]]
done; done

kill "$device" 2>/dev/null || true
echo "View checks passed"
