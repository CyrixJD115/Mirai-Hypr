#!/usr/bin/env bash
# Exercise all built-in widgets, overlay modes, both bar orientations and shell
# panels under Hyprland. Use a fresh directory: tests/widgets.sh build/t-widgets
if [[ -z ${INNER:-} ]]; then
    set -eu
    cd "$(dirname "$0")/.."
    cargo build --locked --release --manifest-path tests/mouse/Cargo.toml --target-dir build/mouse
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    cp -a "${SHELL_DIR:-$PWD/shell}" "$work/shell"
    export DESKTOP_JSON="$work/desktop.json" SHELL_JSON="$work/shell.json" SHELL_DIR="$work/shell"
    # Wait until the actual loader and reveal finish before changing pages.
    sed -i '/Holo { id: back;/a\            Connections { target: back; function onOpenChanged() { if (back.open === 1 && load.status === Loader.Ready) console.info("revealed", one.wid) } }' "$SHELL_DIR/widgets/Layer.qml"
    echo '{"startup":"none","voice":"off","theme":"furarchy-midnight"}' > "$DESKTOP_JSON"
    echo '{"overlay":{"compact":true},"policies":{"ai":1,"weeb":0},"dock":{"enable":true,"hide":"never"},"island":{"enable":true,"notifications":false},"updates":{"enableCheck":false}}' > "$SHELL_JSON"
    FURARCHY_CODEX_PREVIEW="$PWD/tests/codex-preview.json" PART=run RUN='source "$ROOT/tests/widgets.sh"' tests/shell.sh "$1"
    if grep -E 'WARN scene:|WARN qml: widgets|TypeError:|ReferenceError:|Binding loop|Model size of -' "$1/shell.log"; then exit 1; fi
    for view in widgets-0 compact reverse spread pinned still right launcher themes cheatsheet notifications codex-hover vertical mini soft soft-game; do
        test -s "$1/$view.png"
    done
    echo 'Passed widget and panel smoke test'
    exit
fi

set -o pipefail
hyprctl eval 'hl.config({debug={suppress_errors=true}})'
W=$HOME/.config/furarchy/widgets.json
den widget types --json > "$OUT/types.json"
python3 -I - "$OUT" <<'PY'
import sys,json
from pathlib import Path
folder=Path(sys.argv[1])
items=[x for x in json.loads((folder/'types.json').read_text()) if not x.get("own")]
print('Testing', len(items), 'widget types')
for i in range(0,len(items),12):
    out=[]
    for j,w in enumerate(items[i:i+12]):
        out.append(dict(id="test-"+w['name'],kind=w['name'],screen="",set={},x=(j%4+.5)/4,y=(j//4+.65)/3.3,scale=.76,opacity=1,turn=0,tone="accent",back=w.get('back','glass')))
    (folder/f"widgets-{i//12}.json").write_text(json.dumps(out))
PY
for w in "$OUT"/widgets-*.json; do
    cp "$w" "$W.tmp" && mv "$W.tmp" "$W"
    for id in $(jq -r '.[].id' "$w"); do
        for _ in {1..120}; do grep -Fq "revealed $id" "$OUT/shell.log" && break; sleep .2; done
        grep -Fq "revealed $id" "$OUT/shell.log" || { echo "Widget did not open: $id"; return 1; }
    done
    shot "$(basename "$w" .json)" 1.4
done
echo '[]' >"$W"
sleep .6
ui overlay toggle; shot compact 1.5; ui overlay toggle; sleep .8
ui overlay toggle; sleep .18; ui overlay toggle; sleep .1; ui overlay toggle; shot reverse 1.2; ui overlay toggle; sleep .9
den set shell:overlay.compact false; den widget add codex .37 .43 gamebar; sleep .8
ui overlay toggle; shot spread 1.4; ui overlay toggle; sleep .9
den widget set codex pin true; shot pinned 1
den widget set codex pin false; sleep .6
den set desktop:motion false; sleep .7
ui overlay toggle; shot still .5; ui overlay toggle; sleep .5
den set desktop:motion true; sleep .5; den set shell:overlay.compact true; sleep .7
den set desktop:holoReveal scan; sleep .7
ui sidebarRight open; shot right 1.6; ui sidebarRight close
ui ui launcher; shot launcher 1.6; ui ui close
ui ui themes; shot themes 1.6; ui ui close
den set desktop:holoReveal sweep; sleep .5
ui cheatsheet open; shot cheatsheet 1.5; ui cheatsheet close
notify-send "FurArchy" "The sweep is working"; shot notifications 1.5
for meter in model cards percent segments; do
    den set shell:bar.codexMeter "$meter" || return 1
    shot "codex-$meter" .9
done
den set shell:bar.codexBudget 8
sleep .7
mouse="$ROOT/build/mouse/release/mouse"
"$mouse" hover 80 18 4 &
shot codex-hover 2.5
wait "$!"
"$mouse" hover 500 500 .1
den set shell:bar.vertical true; sleep 1; ui bar close; sleep .7; ui bar open; shot vertical 1.4
den set shell:bar.showResources false; den set shell:bar.showMedia false; sleep .5; shot mini 1
den set shell:bar.vertical false; sleep .9
den set desktop:hologram false; sleep .7
ui ui launcher; shot soft 1.5; ui ui close; sleep 1
ui overlay toggle; shot soft-game 1.4; ui overlay toggle; sleep 1
