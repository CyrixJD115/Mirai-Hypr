#!/usr/bin/env bash
# Drawers: panels in panels, opened, filled and moved with a real pointer.
# After building Den, run tests/panels-drawers.sh build/test-panels-drawers.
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
  {"id":"dr","kind":"drawer","set":{"words":"Tools"}},{"id":"s1","kind":"space","set":{}},{"id":"workspaces","kind":"workspaces","set":{}},
  {"id":"s2","kind":"space","set":{}},{"id":"clock","kind":"clock","set":{}},{"id":"left","kind":"left","set":{}},{"id":"right","kind":"right","set":{}}]},
 {"id":"in","name":"In","screens":[],"within":"dr","set":{"design":"floating"},"parts":[
  {"id":"cpu","kind":"meter","set":{}},{"id":"deep","kind":"drawer","set":{}}]},
 {"id":"in2","name":"Deep","screens":[],"within":"deep","set":{"design":"floating"},"parts":[{"id":"tools","kind":"buttons","set":{}}]},
 {"id":"dock","name":"Dock","screens":[],"set":{"edge":"bottom","fit":"content","design":"floating","thick":62,"icon":44,"gap":0},"parts":[
  {"id":"start","kind":"start","set":{}},{"id":"apps","kind":"apps","set":{}},{"id":"dd","kind":"drawer","set":{"opens":"hover"}}]},
 {"id":"low","name":"Low","screens":[],"within":"dd","set":{"design":"floating","thick":62},"parts":[{"id":"mem","kind":"meter","set":{"metric":"memory"}}]},
 {"id":"lost","name":"Lost","screens":[],"within":"gone","set":{"edge":"left","fit":"content"},"parts":[{"id":"disk","kind":"meter","set":{"metric":"disk"}}]}]}
J
    unset AUDIO
    SHELL_JSON="$out/config.json" DESKTOP_JSON="$out/settings.json" PANELS_JSON="$out/panels.json" \
        PART=run RUN='(set -e; source "$ROOT/tests/panels-drawers.sh")' tests/shell.sh "$out"
    grep -q 'Drawer checks passed' "$out/run.log"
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

up() { panels places | jq -r '[to_entries[] | select(.value.shown) | .key | split("@")[0]] | sort | join(" ")'; }
file() { jq -r "$1" "$HOME/.config/furarchy/panels.json"; }

echo "closed at first; one whose drawer is gone stands alone"
eventually is "bar dock lost" up; shot closed .3

echo "a click opens it, and another one the drawer in it"
"$mouse" click $(part dr); eventually is "bar dock in lost" up; calm
"$mouse" click $(part deep); eventually is "bar dock in in2 lost" up; shot nested .6
# Each lies beside the one it comes from, on the screen, and not over it.
panels places | jq -e 'with_entries(.key |= split("@")[0]) | .bar.y + .bar.height <= .in.y and .in.y + .in.height <= .in2.y and .in2.x >= 0' >/dev/null

echo "they fold up together when the pointer leaves"
"$mouse" hover 960 640 1.6; eventually is "bar dock lost" up

echo "this one opens when pointed at, and stays while one is in it"
"$mouse" hover $(part dd) 1.2; eventually is "bar dock lost low" up; "$mouse" hover $(part mem) 1.4; is "bar dock lost low" up; shot hovered .1
panels places | jq -e 'with_entries(.key |= split("@")[0]) | .low.y + .low.height <= .dock.y' >/dev/null
"$mouse" hover 960 640 1.6; eventually is "bar dock lost" up
panels drawer dr; eventually is "bar dock in lost" up; sleep 1; is "bar dock in lost" up; panels drawer dr; eventually is "bar dock lost" up

echo "it is edited like any other panel"
panels pick tools; calm; is in2 panel; is "bar dock in in2 lost" up; shot edited .6
edit places | jq -e '.drawer.y >= 140 and (.ruler == null)' >/dev/null
panels pick bar; calm; is "bar dock lost" up
"$mouse" click $(part dr); eventually is dr picked; eventually is "bar dock in lost" up

echo "a part goes in, by dragging it over the drawer"
panels pick cpu; calm; move $(part clock) $(part cpu); [[ $(order in) == *clock* && $(order bar) != *clock* ]]
key -M ctrl z -m ctrl; calm; [[ $(order bar) == *clock* ]]
panels pick bar; calm; at=$(part dr); "$mouse" hold $(part clock) $at & sleep 1.1; up; is "bar dock in lost" up; grim "$OUT/sprung.png"; wait $!; calm

echo "but never into itself"
panels pick deep; calm; before=$(file '.panels | length'); move $(part deep) $(part tools); [[ $(file '.panels | length') == "$before" && $(order in) == *deep* ]]

echo "a copy has its own of everything, and goes with all that is in it"
panels pick dr; calm; key -M ctrl d -m ctrl; calm; [[ $(file '.panels | length') == $((before + 2)) ]]
[[ $(file '[.panels[], .panels[].parts[]] | map(.id) | (length == (unique | length))') == true ]]
key -k Delete; calm; [[ $(file '.panels | length') == "$before" ]]
edit find drawer | jq -e '.[0][0] == "Add Drawer"' >/dev/null; key drawer; key -k Return; calm; [[ $(file '.panels | length') == $((before + 1)) ]]; shot empty .4
click remove:"$(file '.panels[-1].id')"; calm; [[ $(file '.panels | length') == "$before" ]]

echo "the way to a sidebar stays, in a drawer as well"
panels pick cpu; calm; move $(part left) $(part cpu); [[ $(order in) == *left* ]]
panels pick dr; calm; key -k Delete; [[ $(state | jq -r .problem) == *last* && $(order bar) == *dr* ]]
! den panel remove dr 2>/dev/null
click undo-all; calm; key -k Escape; key -k Escape; eventually is false now editing; eventually is "bar dock lost" up; shot done .5
kill "$device" 2>/dev/null || true
echo "Drawer checks passed"
