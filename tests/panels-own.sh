#!/usr/bin/env bash
# Widgets in panels, and parts people build themselves, in an isolated desktop.
# After building Den, run tests/panels-own.sh build/test-panels-own.
if [[ -z ${INNER:-} ]]; then
    set -eu
    cd "$(dirname "$0")/.."
    out=$(realpath -m "${1:?pass a fresh output directory}")
    test ! -e "$out"
    test -x apps/target/release/den
    if command -v node >/dev/null; then node tests/made.js; fi
    cargo build --release --locked --manifest-path tests/mouse/Cargo.toml --target-dir build/mouse
    mkdir -p "$out"
    echo '{"startup":"none","voice":"off","hologram":true}' >"$out/settings.json"
    echo '{"policies":{"ai":1,"weeb":0},"island":{"enable":false},"updates":{"enableCheck":false}}' >"$out/config.json"
    cat >"$out/panels.json" <<J
{"main":"","panels":[
 {"id":"bar","name":"Bar","screens":[],"set":{"edge":"top"},"parts":[
  {"id":"left","kind":"left","set":{}},
  {"id":"mine","kind":"made","set":{"reads":"printf 'one\\\\n%s\\\\n' \"\$OWN_WORD\"","every":1,"click":"echo click >>$out/ran","up":"echo up >>$out/ran","offers":[{"key":"word","title":"Word","kind":"text","default":"two"}],
    "pieces":[{"kind":"icon","symbol":"pets"},{"kind":"text","words":"{out} {out.2} {out.7}"},{"kind":"text","words":"hidden","if":"out = none"},{"kind":"ring","value":"cpu","number":true},{"kind":"bar","value":"memory"},{"kind":"graph","value":"cpu"},{"kind":"gap","line":true},{"kind":"button","run":"echo button >>$out/ran"}]}},
  {"id":"broken","kind":"made","set":{"pieces":[{"kind":"window"},{"kind":"text","words":"{cpu"},{"kind":"ring","value":"alert(1)","if":"((("},null,7,{"kind":"text","words":"still here"}]}},
  {"id":"theirs","kind":"made","set":{"from":"https://example.org/who/what","reads":"echo stolen >>$out/bad; echo x","pieces":[{"kind":"text","words":"{out}"},{"kind":"button","run":"echo stolen >>$out/bad"}]}},
  {"id":"space","kind":"space","set":{}},{"id":"empty","kind":"made","set":{}},{"id":"right","kind":"right","set":{}}]},
 {"id":"low","name":"Low","screens":[],"set":{"edge":"bottom","thick":80,"design":"floating"},"parts":[
  {"id":"calendar","kind":"widget","set":{"widget":"calendar"}},{"id":"network","kind":"widget","set":{"widget":"network"}},
  {"id":"gone","kind":"widget","set":{"widget":"nobody"}},{"id":"none","kind":"widget","set":{}}]}]}
J
    unset AUDIO
    SHELL_JSON="$out/config.json" DESKTOP_JSON="$out/settings.json" PANELS_JSON="$out/panels.json" \
        PART=run RUN='(set -e; source "$ROOT/tests/panels-own.sh")' tests/shell.sh "$out"
    grep -q 'Own part checks passed' "$out/run.log"
    if grep -E '@(panel|widgets)/.*(Error|loop|not a type|not found)|panel part|TypeError:|ReferenceError:|Binding loop' "$out/shell.log"; then exit 1; fi
    exit
fi

[[ $FURARCHY_QUIET == 1 && -S "$XDG_RUNTIME_DIR/wl-host" ]] || return 2
set -E
trap 'echo "Failed at line $LINENO: $BASH_COMMAND"' ERR
mouse="$ROOT/build/mouse/release/mouse"
"$mouse" hover 900 600 300 &
device=$!
panels() { qs -p "$SH" ipc call panels "$@"; }
edit() { qs -p "$SH" ipc call panelEdit "$@"; }
place() { panels places | jq -e --arg id "$1" "[.[].parts[] | select(.id == \$id)][0] | $2"; }
at() { edit places | jq -er --arg n "$1" '.[$n] | "\(.x + .width / 2 | floor) \(.y + .height / 2 | floor)"'; }
state() { edit state | jq -r ".$1"; }
parts() { den panel list --json | jq -r --arg p "$1" '[.panels[] | select(.id == $p) | .parts[].id] | join(" ")'; }
has() { den panel list --json | jq -c --arg id "$1" "[.panels[].parts[] | select(.id == \$id)][0].set${2:-}"; }
eventually() { for _ in {1..50}; do if "$@" 2>/dev/null; then return 0; fi; sleep .1; done; echo "Timed out waiting for $*"; return 1; }
is() { [[ $("${@:2}") == "$1" ]]; }
ran() { grep -c "$1" "$OUT/ran" 2>/dev/null || true; }
aside() { "$mouse" hover 900 600 .1; }
click() { "$mouse" click $1 $2; }
sends() { hyprctl eval "hl.dispatch(hl.dsp.send_shortcut({ mods = '${2:-}', key = '$1' }))" >/dev/null; sleep .3; }

echo "pieces show, bad ones do not, and nothing breaks"
sleep 1.5; shot parts .1
(( $(place mine .width) > 200 && $(place broken .width) > 40 && $(place empty .width) > 8 ))
(( $(place calendar .width) < 60 && $(place network .width) > 100 )) # small enough, or an icon
(( $(place gone .width) > 8 && $(place none .width) > 8 ))

echo "clicks and scrolling run what they should"
read -r x y < <(part mine); left=$(place mine .x)
click $((left + 8)) "$y"; eventually is 1 ran click
"$mouse" scroll "$x" "$y" -1; scrolled() { (( $(ran up) > 0 )); }; eventually scrolled
click $((left + $(place mine '.width | floor') - 9)) "$y"; eventually is 1 ran button; [[ $(ran click) == 1 ]]

echo "somebody else's runs nothing before it may"
[[ ! -e "$OUT/bad" ]]
read -r x y < <(part theirs); click $(( $(place theirs '.x + .width | floor') - 6 )) "$y"; shot asks 1
[[ ! -e "$OUT/bad" ]]
den panel set theirs allowed true; eventually test -s "$OUT/bad"; aside
den panel undo; sleep .5

echo "a widget opens, stays with a click, and keeps its own options"
read -r x y < <(part calendar)
"$mouse" hover "$x" "$y" 1.6 & sleep 1.3; shot peek .1; wait $! || true
click "$x" "$y"; aside; shot pinned 1; click "$x" "$y"; aside
den panel set calendar own.monday true; [[ $(has calendar '["own.monday"]') == true ]]
if den panel set calendar own.nope 1 2>/dev/null || den panel set calendar widget nobody 2>/dev/null; then echo "took what is not there"; false; fi
den panel set calendar widget clock; [[ $(has calendar) == '{"widget":"clock"}' ]]; sleep .8; den panel undo; den panel undo

echo "bad pieces are named"
den panel set mine pieces '[{"kind":"icon"},{"kind":"ring","value":"cpux"}]' 2>&1 | grep -q "piece 2 (ring): value: there is no 'cpux'"
[[ $(has mine '.pieces | length') == 8 ]]

echo "own options reach the command"
den panel set mine own.word three; sleep 1.5; shot offered .1

echo "built with the mouse and the keys"
panels pick empty; eventually is true state editing; sleep 1.2
for kind in icon text ring; do click $(at "add-piece:$kind"); sleep .7; done
eventually is '["icon","text","ring"]' has empty '.pieces | map(.kind)'; shot built .3
sends Return; sleep .5 # folds the last one up
read -r x y < <(at piece:0); read -r _ z < <(at piece:2)
"$mouse" drag "$x" "$y" "$x" $((z + 12)); sleep .9; eventually is '["text","ring","icon"]' has empty '.pieces | map(.kind)'; shot dragged .1
sends Up ALT; eventually is '["text","icon","ring"]' has empty '.pieces | map(.kind)'
sends Up; sends d CTRL; eventually is '["text","text","icon","ring"]' has empty '.pieces | map(.kind)'
sends Delete; eventually is '["text","icon","ring"]' has empty '.pieces | map(.kind)'
den panel undo; eventually is 4 has empty '.pieces | length'; den panel redo; sleep .5

echo "kept and thrown away with the mouse"
kept="$HOME/.config/furarchy/parts/me/part.json"
click $(at own-name); sleep .4; sends m; sends e; click $(at own-save)
eventually test -f "$kept"; eventually at own:me >/dev/null; [[ $(jq '.pieces | length' "$kept") == 3 ]]; shot saved .8
click $(at forget:me); gone() { [[ ! -e "$kept" ]]; }; eventually gone; sleep .5; if at own:me 2>/dev/null; then echo "its tile stays"; false; fi

echo "kept under a name, used, given away and forgotten"
den panel save empty "My First"
[[ -f "$HOME/.config/furarchy/parts/my-first/part.json" ]]; eventually at own:my-first >/dev/null
if den panel save empty "My first" 2>/dev/null; then echo "wrote over it"; false; fi
eventually is true jq -n "$(edit find "my first" | jq 'any(.[]; .[0] == "Add My First")')"
new=$(den panel place my-first bar 1); [[ $(parts bar) == "left $new "* && $(has "$new" .saved) == '"my-first"' ]]; sleep .8
den panel share "$new" | jq '.title = "Gift" | .set.click = "true"' >"$OUT/gift.json"
den panel paste <"$OUT/gift.json" | tee "$OUT/paste.txt"; grep -q '^  true$' "$OUT/paste.txt"
got=$(den panel place gift bar); [[ $(has "$got" .from) == '"pasted"' ]]
if jq '.set.allowed = true' "$OUT/gift.json" | den panel paste 2>/dev/null; then echo "it allowed itself"; false; fi
shot kept .8
den panel forget gift; den panel forget my-first; [[ $(has "$got" .saved) == '"gift"' ]]
if den panel forget heat 2>/dev/null; then echo "forgot one that comes with the shell"; false; fi
den panel remove "$got"; den panel remove "$new"; panels done; sleep .6

echo "the ready ones, on every edge, thin and thick"
for name in heat traffic trio elsewhere room player updates; do den panel place "$name" bar 2 >/dev/null; done
for edge in left right bottom top; do for thick in 24 128; do
    den panel set bar edge $edge bar thick $thick; sleep 1.3; shot "$edge-$thick" .1
    panels places | jq -e --argjson t $thick 'to_entries[] | select(.key | startswith("bar@")) | .value | (if .width > .height then .height else .width end) == $t' >/dev/null
done; done
den panel set bar thick 40

echo "nothing runs for one that is hidden"
den panel set bar hide auto; sleep 1.2; n=$(wc -l <"$OUT/bad"); : >"$OUT/ran"
den panel set mine reads "echo look >>$OUT/ran"; sleep 2.5; [[ $(ran look) == 0 ]]
den panel set bar hide always; eventually test -s "$OUT/ran"; [[ $(wc -l <"$OUT/bad") == "$n" ]]

kill "$device" 2>/dev/null || true
echo "Own part checks passed"
