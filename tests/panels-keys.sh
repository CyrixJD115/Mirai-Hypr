#!/usr/bin/env bash
# Through the panels with the keys: the light, drawers, menus and the way back.
# After building Den, run tests/panels-keys.sh build/test-panels-keys.
if [[ -z ${INNER:-} ]]; then
    set -eu
    cd "$(dirname "$0")/.."
    out=$(realpath -m "${1:?pass a fresh output directory}")
    test ! -e "$out"
    mkdir -p "$out"
    echo '{"startup":"none","voice":"off","hologram":true}' >"$out/settings.json"
    echo '{"policies":{"ai":1,"weeb":0},"island":{"enable":false},"updates":{"enableCheck":false}}' >"$out/config.json"
    cat >"$out/panels.json" <<'J'
{"main":"","panels":[
 {"id":"bar","name":"Bar","screens":[],"set":{"edge":"top"},"parts":[
  {"id":"left","kind":"left","set":{}},{"id":"drawer","kind":"drawer","set":{}},{"id":"s1","kind":"space","set":{}},
  {"id":"clock","kind":"clock","set":{}},{"id":"lamp","kind":"run","set":{"onClick":"signal","command":"lamp"}},{"id":"right","kind":"right","set":{}}]},
 {"id":"dock","name":"Dock","screens":[],"set":{"edge":"bottom","design":"floating","fit":"content","hide":"auto"},"parts":[
  {"id":"start","kind":"start","set":{}},{"id":"spark","kind":"run","set":{"onClick":"signal","command":"spark"}}]},
 {"id":"inner","name":"Drawer","within":"drawer","screens":[],"set":{"design":"floating"},"parts":[
  {"id":"load","kind":"meter","set":{}},{"id":"deep","kind":"run","set":{"onClick":"signal","command":"deep"}}]}]}
J
    unset AUDIO
    SHELL_JSON="$out/config.json" DESKTOP_JSON="$out/settings.json" PANELS_JSON="$out/panels.json" \
        PART=run RUN='(set -e; source "$ROOT/tests/panels-keys.sh")' tests/shell.sh "$out"
    grep -q 'Key checks passed' "$out/run.log"
    if grep -E '@panel/.*(Error|loop|not a type|not found|nable to assign)|TypeError:|ReferenceError:|Binding loop' "$out/shell.log"; then exit 1; fi
    exit
fi

[[ $FURARCHY_QUIET == 1 && -S "$XDG_RUNTIME_DIR/wl-host" ]] || return 2
set -E
trap 'echo "Failed at line $LINENO: $BASH_COMMAND"; panels walked; grim "$OUT/failed.png"' ERR
panels() { qs -p "$SH" ipc call panels "$@"; }
key() { for k in "$@"; do wtype -k "$k"; sleep .15; done; }
at() { [[ $(panels walked) == "$1" ]]; }
on() { panels signals | tr -d ' "[]' | tr , '\n' | grep -qx "$1"; }
eventually() { for _ in {1..40}; do if "$@"; then return; fi; sleep .1; done; echo "Timed out waiting for: $*"; return 1; }

sleep 2
echo "the light begins at the bottom, and a hidden panel comes out for it"
panels walk; eventually at start; sleep .6; grim "$OUT/dock.png"
key Right; eventually at spark
echo "it goes round, and on to the next panel"
key Right; eventually at start; key Tab; eventually at left
echo "Enter presses, and the keys are free again"
key End Left; eventually at lamp; key Return; eventually on lamp; eventually at ""
echo "into a drawer, back out of it, and away"
panels walk; eventually at start; key Tab; eventually at left; key Right; eventually at drawer
key Return; eventually at load; sleep .5; grim "$OUT/drawer.png"
key Escape; eventually at drawer; key Down; eventually at load; key Right; eventually at deep; key Return; eventually on deep; eventually at ""
echo "Escape ends it"
panels walk; eventually at start; key Escape; eventually at ""
echo "E edits what it is on"
panels walk; eventually at start; key e; eventually eval 'qs -p $SH ipc call panelEdit state | jq -e "(.editing and .picked == \"start\")" >/dev/null'
echo "a controller edits: along, up it goes, along with it, down, over to the other panel, a copy, away"
pad() { for k in "$@"; do qs -p "$SH" ipc call panelEdit pad "$k"; sleep .2; done; }
state() { qs -p "$SH" ipc call panelEdit state | jq -r ".$1"; }
order() { jq -c --arg p "$1" '[.panels[] | select(.id == $p) | .parts[].id]' "$HOME/.config/furarchy/panels.json"; }
saved() { [[ $(order "$1") == "$2" ]]; }
pad right; [[ $(state picked) == spark ]]
pad take left back; eventually saved dock '["spark","start"]'
pad copy; eventually saved dock '["spark","run","start"]'
pad remove; eventually saved dock '["spark","start"]'
pad previous; eventually saved dock '["spark","run","start"]'
pad up; [[ $(state panel) != dock ]]
grim "$OUT/pad.png"; pad menu; [[ $(state editing) == false ]]
echo "Key checks passed"
