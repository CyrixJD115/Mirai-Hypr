#!/usr/bin/env bash
# Files and apps that are dropped on a panel, also into a drawer that opens for it.
# After building Den, run tests/panels-drop.sh build/test-panels-drop. Needs GTK 4 for Python.
if [[ -z ${INNER:-} ]]; then
    set -eu
    cd "$(dirname "$0")/.."
    out=$(realpath -m "${1:?pass a fresh output directory}")
    test ! -e "$out"
    python3 -c 'import gi; gi.require_version("Gtk", "4.0")'
    cargo build --release --locked --manifest-path tests/mouse/Cargo.toml --target-dir build/mouse
    mkdir -p "$out"
    echo '{"startup":"none","voice":"off","hologram":true}' >"$out/settings.json"
    echo '{"policies":{"ai":1,"weeb":0},"island":{"enable":false},"updates":{"enableCheck":false}}' >"$out/config.json"
    cat >"$out/panels.json" <<'J'
{"main":"","panels":[
 {"id":"bar","name":"Bar","screens":[],"set":{"edge":"top"},"parts":[
  {"id":"left","kind":"left","set":{}},{"id":"drawer","kind":"drawer","set":{}},{"id":"s1","kind":"space","set":{}},{"id":"right","kind":"right","set":{}}]},
 {"id":"dock","name":"Dock","screens":[],"set":{"edge":"bottom","design":"floating","fit":"content"},"parts":[{"id":"start","kind":"start","set":{}},{"id":"clock","kind":"clock","set":{}}]},
 {"id":"inner","name":"Drawer","within":"drawer","screens":[],"set":{"design":"floating"},"parts":[{"id":"load","kind":"meter","set":{}},{"id":"deep","kind":"run","set":{}}]}]}
J
    unset AUDIO
    SHELL_JSON="$out/config.json" DESKTOP_JSON="$out/settings.json" PANELS_JSON="$out/panels.json" \
        PART=run RUN='(set -e; source "$ROOT/tests/panels-drop.sh")' tests/shell.sh "$out"
    grep -q 'Drop checks passed' "$out/run.log"
    if grep -E '@panel/.*(Error|loop|not a type|not found|nable to assign)|TypeError:|ReferenceError:|Binding loop' "$out/shell.log"; then exit 1; fi
    exit
fi

[[ $FURARCHY_QUIET == 1 && -S "$XDG_RUNTIME_DIR/wl-host" ]] || return 2
set -E
trap 'echo "Failed at line $LINENO: $BASH_COMMAND"; jq -c .panels "$saved"; grim "$OUT/failed.png"' ERR
mouse="$ROOT/build/mouse/release/mouse"
saved="$HOME/.config/furarchy/panels.json"
panels() { qs -p "$SH" ipc call panels "$@"; }
part() { panels places | jq -er --arg id "$1" '[.[].parts[] | select(.id == $id)][0] | "\(.x + .width / 2 | floor) \(.y + .height / 2 | floor)"'; }
of() { jq -c --arg p "$1" ".panels[] | select(.id == \$p) | $2" "$saved"; }
eventually() { for _ in {1..40}; do if "$@"; then return; fi; sleep .1; done; echo "Timed out waiting for: $*"; return 1; }
has() { [[ $(of "$1" "$2") == "$3" ]]; }

mkdir -p "$HOME/a dir"
echo hi >"$HOME/it's.txt"
python3 "$ROOT/tests/drag-files.py" "$HOME/it's.txt" "$HOME/a dir" & window=$!
sleep 3

echo "files become buttons that open them, where they are let go"
"$mouse" hold 960 600 500 20
eventually has bar '[.parts[].kind]' '["left","drawer","run","run","space","right"]'
has bar '[.parts[2, 3].set.symbol]' '["description","folder_open"]'
# The shell reads this once more: a quote in the name must not end it.
[[ $(sh -c "$(of bar '.parts[2].set.click' | jq -r . | sed 's/^xdg-open/printf %s/')") == "$HOME/it's.txt" ]]
sleep .5; grim "$OUT/files.png"

echo "a drawer opens for them"
read -r x y <<<"$(part drawer)"
"$mouse" via 960 600 "$x" "$y" "$x" $((y + 44))
eventually has inner '[.parts[].kind] | map(select(. == "run")) | length' 3
sleep .8; [[ $(panels places | jq '[to_entries[] | select(.key | startswith("inner@"))] | length') == 0 ]]
kill "$window"; sleep .5

echo "an app out of the start menu"
"$mouse" click $(part start); sleep 1.2; grim "$OUT/start.png"
"$mouse" hold 680 780 760 20
eventually has bar '[.parts[] | select(.kind == "apps") | .set.only]' '["pinned"]'
echo "Drop checks passed"
