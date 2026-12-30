#!/usr/bin/env bash
# What panels do by themselves: rules, signals and profiles.
# After building Den, run tests/panels-rules.sh build/test-panels-rules.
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
 {"id":"bar","name":"Bar","screens":[],"set":{"edge":"top"},
  "rules":[{"when":[{"what":"signal","how":"is","value":"focus"}],"set":{"thick":60,"edge":"bottom"}}],"parts":[
  {"id":"left","kind":"left","set":{}},{"id":"run","kind":"run","set":{"onClick":"signal","command":"focus","words":"Focus"}},{"id":"s1","kind":"space","set":{}},
  {"id":"workspaces","kind":"workspaces","set":{}},{"id":"s2","kind":"space","set":{}},
  {"id":"clock","kind":"clock","set":{},"rules":[{"when":[{"what":"pointed","how":"is","value":"run"}],"set":{"hidden":true}}]},
  {"id":"battery","kind":"weather","set":{},"rules":[{"when":[{"what":"windows","how":"above","value":0}],"set":{"hidden":true}}]},
  {"id":"right","kind":"right","set":{}}]}],
 "profiles":[{"name":"Work","when":[{"what":"windows","how":"above","value":1}],"main":"","panels":[
  {"id":"bar","name":"Bar","screens":[],"set":{"edge":"left"},"parts":[{"id":"left","kind":"left","set":{}},{"id":"apps","kind":"apps","set":{}},{"id":"right","kind":"right","set":{}}]}]}]}
J
    unset AUDIO
    SHELL_JSON="$out/config.json" DESKTOP_JSON="$out/settings.json" PANELS_JSON="$out/panels.json" \
        PART=run RUN='(set -e; source "$ROOT/tests/panels-rules.sh")' tests/shell.sh "$out"
    grep -q 'Rule checks passed' "$out/run.log"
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

file() { jq -r "$1" "$HOME/.config/furarchy/panels.json"; }
where() { panels places | jq -r '[.[] | if .width > .height then (if .y < 500 then "top" else "bottom" end) else (if .x < 900 then "left" else "right" end) end] | join(" ")'; }
profile() { panels profiles | jq -r .now; }
has() { [[ " $(order bar) " == *" $1 "* ]]; }
hasnt() { ! has "$1"; }

echo "a part goes away while the pointer is on another"
eventually has clock; "$mouse" hover $(part run) 1.5 & sleep 1.2; hasnt clock; wait $!; "$mouse" hover 960 640 .2; eventually has clock

echo "a click switches a signal, and the panel listens"
is top where; "$mouse" click $(part run); eventually is bottom where; calm; is 60 eval "panels places | jq '.[].height'"; shot signalled .4
# Nothing of it is written down.
[[ $(file '.panels[0].set.edge') == top ]]
panels tell focus off; eventually is top where; den panel signal focus on; eventually is bottom where; den panel signal focus; eventually is top where

echo "windows count"
kitty -e sleep 400 & eventually hasnt battery; is Everyday profile

echo "a profile comes by itself, and goes again"
kitty -e sleep 400 & second=$!; for _ in 1 2 3 4; do sleep 1; done; is Work profile; eventually is left where; shot work .5
[[ $(den panel profile --json | jq -r .now) == Work ]]; den panel list | grep -q apps; ! den panel list | grep -q workspaces
kill "$second"; sleep 2.5; is Everyday profile; eventually is top where

echo "but the user has the last word"
kitty -e sleep 400 & second=$!; sleep 4; is Work profile; panels profile Everyday; eventually is Everyday profile; sleep 2; is Everyday profile
panels edit; calm; panels done; sleep 2; is Everyday profile; kill "$second"; sleep 2.5; is Everyday profile

echo "while one edits, all is as it is set"
panels tell focus on; eventually is bottom where; panels pick bar; eventually is top where

echo "a rule is made with the mouse"
panels pick clock; calm; click tab:Rules; shot rules .4; click rule-remove:0; calm; [[ $(file '.panels[0].parts[] | select(.id == "clock") | .rules // [] | length') == 0 ]]
click rule-add; click cond-add; key scr; key -k Return; calm; shot made .4
rule() { file '.panels[0].parts[] | select(.id == "clock") | .rules[0]'; }
[[ $(rule | jq '.when | length') == 1 ]]; what=$(rule | jq -r '.when[0].what'); [[ $what == screens ]]
key -M ctrl z -m ctrl; calm; [[ $(rule | jq '.when | length') == 0 ]]

echo "another profile, like this one, with a name"
click profile-add; calm; is Another profile; [[ $(file '.profiles | length') == 2 && $(file '.profiles[1].panels[0].parts | length') == 8 ]]; shot another .4
panels pick bar; calm; click edge:bottom; calm; [[ $(file '.profiles[1].panels[0].set.edge // "bottom"') == bottom && $(file '.panels[0].set.edge') == top ]]
click profile:Everyday; calm; is Everyday profile; is top where; click profile:Another; calm; is bottom where
den panel profile set Another name Evening; calm; is Everyday profile; click profile:Evening; is Evening profile
click profile-remove; calm; is Everyday profile; [[ $(file '.profiles | length') == 1 ]]
! den panel profile Nowhere 2>/dev/null
! den panel set clock rules '[{"when":[{"what":"moon","how":"is","value":1}],"set":{}}]' 2>/dev/null
click undo-all; calm; key -k Escape; key -k Escape; eventually is false now editing; shot done .5
kill "$device" 2>/dev/null || true
echo "Rule checks passed"
