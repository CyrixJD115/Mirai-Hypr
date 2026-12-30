#!/usr/bin/env bash
# Edits the panels with a real pointer and keys in an isolated desktop.
# After building Den, run tests/panels-edit.sh build/test-panels-edit.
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
  {"id":"workspaces","kind":"workspaces","set":{}},{"id":"clock","kind":"clock","set":{}},
  {"id":"s2","kind":"space","set":{}},{"id":"tray","kind":"tray","set":{}},{"id":"right","kind":"right","set":{}}]},
 {"id":"dock","name":"Dock","screens":[],"set":{"edge":"bottom","fit":"content","design":"floating","thick":62,"icon":44,"gap":0},"parts":[
  {"id":"start","kind":"start","set":{}},{"id":"apps","kind":"apps","set":{}}]}]}
J
    unset AUDIO
    SHELL_JSON="$out/config.json" DESKTOP_JSON="$out/settings.json" PANELS_JSON="$out/panels.json" \
        PART=run RUN='(set -e; source "$ROOT/tests/panels-edit.sh")' tests/shell.sh "$out"
    grep -q 'Panel edit checks passed' "$out/run.log"
    if grep -E '@panel/.*(Error|loop|not a type|not found|nable to assign)|TypeError:|ReferenceError:|Binding loop' "$out/shell.log"; then exit 1; fi
    exit
fi

[[ $FURARCHY_QUIET == 1 && -S "$XDG_RUNTIME_DIR/wl-host" ]] || return 2
set -E
trap 'echo "Failed at line $LINENO: $BASH_COMMAND"; state; grim "$OUT/failed.png"' ERR
mouse="$ROOT/build/mouse/release/mouse"
"$mouse" hover 960 600 400 &
device=$!
panels() { qs -p "$SH" ipc call panels "$@"; }
edit() { qs -p "$SH" ipc call panelEdit "$@"; }
state() { edit state; }
is() { [[ $("${@:2}") == "$1" ]]; }
eventually() { for _ in {1..40}; do if "$@" 2>/dev/null; then return 0; fi; sleep .1; done; echo "Timed out waiting for: $*, it is $("${@:3}")"; return 1; }
now() { state | jq -r ".$1"; }
picked() { now picked; }
panel() { now panel; }
order() { panels places | jq -r --arg p "$1@" 'to_entries[] | select(.key | startswith($p)) | [.value.parts[].id] | join(" ")'; }
# An option as it was saved, or nothing when it is the usual one.
saved() { jq -r --arg id "$1" --arg k "$2" '[.panels[], .panels[].parts[]] | map(select(.id == $id))[0].set[$k] | if . == null then "" else . end' "$HOME/.config/furarchy/panels.json"; }
# The middle of a part of a panel, or of something of the edit mode.
part() { panels places | jq -er --arg id "$1" '[.[].parts[] | select(.id == $id)][0] | "\(.x + .width / 2 | floor) \(.y + .height / 2 | floor)"'; }
spot() { edit places | jq -er --arg n "$1" '.[$n] | "\(.x + .width / 2 | floor) \(.y + .height / 2 | floor)"'; }
click() { "$mouse" click $(spot "$1"); sleep .5; }
move() { "$mouse" drag "$@"; sleep .9; }
key() { wtype "$@"; sleep .35; }
calm() { sleep .8; }

echo "it opens, and the windows make room"
kitty -e sleep 400 & sleep 1.5
panels edit; calm; is true now editing
hyprctl clients -j | jq -e '[.[] | select(.class == "kitty") | .at[0]] | min > 340' >/dev/null
shot opened 1
# All of the settings and the drawer are on the screen.
edit places | jq -e '[.drawer, .card] | all(.x >= 0 and .y >= 0 and .x + .width <= 1920 and .y + .height <= 1080)' >/dev/null

echo "a click picks a part, another one lets it go"
"$mouse" click $(part clock); eventually is clock picked; shot clock 1
"$mouse" click $(part clock); eventually is "" picked

echo "dragging changes the order, also to another panel"
move $(part clock) $(part tray); order bar; [[ $(order bar) == *"s2"*"clock"* ]]
move $(part clock) $(part start); order dock; [[ $(order dock) == *clock* && $(order bar) != *clock* ]]; shot moved .3
key -M ctrl z -m ctrl; calm; [[ $(order bar) == *clock* && $(order dock) != *clock* ]]

echo "a part from the drawer: dragged, and clicked"
before=$(order dock | wc -w); move $(spot part:clock) $(part start); [[ $(order dock | wc -w) == $((before + 1)) ]]
"$mouse" hold $(spot part:media) $(part workspaces) & sleep 1; grim "$OUT/dragging.png"; wait $!; calm
key -k Escape; before=$(order "$(panel)" | wc -w); click part:clock; calm; [[ $(order "$(panel)" | wc -w) == $((before + 1)) ]]

echo "the keys"
panels pick clock; calm; is clock picked; i=$(order bar | tr ' ' '\n' | grep -nx clock | cut -d: -f1)
key -k Right; calm; [[ $(order bar | tr ' ' '\n' | grep -nx clock | cut -d: -f1) == $((i + 1)) ]]
key -k Left; calm; [[ $(order bar | tr ' ' '\n' | grep -nx clock | cut -d: -f1) == "$i" ]]
key -k Tab; [[ $(picked) != clock ]]; key -M shift -k Tab -m shift; eventually is clock picked
n=$(order bar | wc -w); key -M ctrl d -m ctrl; calm; [[ $(order bar | wc -w) == $((n + 1)) && $(picked) != clock ]]
key -k Delete; calm; [[ $(order bar | wc -w) == "$n" ]]
key -M ctrl z -m ctrl; calm; [[ $(order bar | wc -w) == $((n + 1)) ]]
key -M ctrl -M shift z -m shift -m ctrl; calm; [[ $(order bar | wc -w) == "$n" ]]

echo "the last button of a sidebar stays, and it says why"
panels pick left; calm; key -k Delete; [[ $(state | jq -r .problem) == *last* && $(order bar) == *left* ]]; shot refused .6

echo "the search finds parts, cities and settings"
edit find "tokyo clock" | jq -e '.[0][0] == "Clock for Tokyo"' >/dev/null
edit find thickness | jq -e '.[0][0] == "Thickness"' >/dev/null
edit find thickness | jq -e 'length == 2' >/dev/null
edit find dodge | jq -e '.[0] == ["Visibility: Dodge windows", "Bar"]' >/dev/null
panels pick bar; calm
key "thickness"; shot search .6; key -k Return; calm; is thick now lit; shot lit .3
key "thickness 52"; key -k Return; eventually is 52 saved bar thick
key "tokyo"; key -k Return; calm; n=$(picked); [[ $(saved "$n" zone) == Asia/Tokyo ]]; shot tokyo .5
key -k Escape

echo "the bar beside a part"
"$mouse" hover $(part tray) 4 & sleep 1; grim "$OUT/tools.png"; at=$(spot tool:copy); wait $!
"$mouse" hover 960 900 .3; n=$(order bar | wc -w); "$mouse" hover $(part tray) .5; "$mouse" click $at; calm; [[ $(order bar | wc -w) == $((n + 1)) ]]
"$mouse" hover 960 900 .3; "$mouse" hover $(part tray) .5; "$mouse" click $(spot tool:remove); calm; [[ $(order bar | wc -w) == "$n" ]]

echo "the ruler: how thick, and how long"
panels pick bar; calm; at=$(spot across)
"$mouse" drag $at ${at% *} $((${at#* } + 20)); calm; [[ $(saved bar thick) -gt 60 ]]
at=$(spot start); "$mouse" drag $at $((${at% *} + 200)) ${at#* }; calm; is custom saved bar fit; long=$(saved bar length); [[ $long -lt 95 ]]
at=$(spot end); "$mouse" drag $at $((${at% *} - 100)) ${at#* }; calm; is custom saved bar fit; [[ $(saved bar length) -lt $long ]]; shot shorter .6

echo "a panel goes to another edge"
panels pick dock; calm; eventually is dock panel; click edge:left; calm; is left saved dock edge; sleep .8
edit places | jq -e '.drawer.x > 1000 and .card.x + .card.width <= 1920' >/dev/null; shot upright .8
click edge:right; calm; is right saved dock edge; sleep .8; shot upright-right .5
# By a free place at its end, back to the bottom.
at=$(panels places | jq -r '.[] | select(.parts[0].id == "start") | "\(.x + .width / 2 | floor) \(.y + 4)"')
"$mouse" hold $at 1000 1070 & sleep 1; grim "$OUT/carried.png"; wait $!; calm; is "bottom" saved dock edge || is "" saved dock edge

echo "ready-made panels, and away with them"
click "new:Side meters"; sleep 1.2; is side-meters panel; shot made .5
click remove:side-meters; calm; [[ $(state | jq -r .panel) != side-meters ]]
[[ $(jq '.panels | length' "$HOME/.config/furarchy/panels.json") == 2 ]]

echo "back as it was, and one level out at a time"
click undo-all; calm; [[ $(saved bar thick) == "" && $(saved dock edge) == bottom ]]
panels pick clock; calm; key -k Escape; is "" picked; is true now editing
key -k Escape; eventually is false now editing; shot done 1
kill "$device" 2>/dev/null || true
echo "Panel edit checks passed"
