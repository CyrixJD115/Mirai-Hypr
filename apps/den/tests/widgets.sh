#!/usr/bin/env bash
# Den widget transactions and plugin discovery, with no running shell required.
set -euo pipefail
cd "$(dirname "$0")/../../.."
if [[ -z ${DEN:-} ]]; then
    cargo build --locked --manifest-path apps/Cargo.toml -p den
    DEN=$PWD/apps/target/debug/den
fi
box=$(mktemp -d)
trap 'rm -rf "$box"' EXIT
export XDG_CONFIG_HOME="$box/config" XDG_STATE_HOME="$box/state"
unset HYPRLAND_INSTANCE_SIGNATURE
widget() { "$DEN" widget "$@"; }
layout=$XDG_CONFIG_HOME/furarchy/widgets.json
widget check --json | jq -e 'length >= 42 and all(.[]; .api == 1 and .broken == null)' >/dev/null
folder=$(widget new 'Frame counter')
widget check "$folder" >/dev/null
clone=$(widget fork frame-counter 'Second counter')
cmp "$folder/Widget.qml" "$clone/Widget.qml"
jq -e '.title == "Second counter"' "$clone/widget.json" >/dev/null
if widget fork frame-counter 'Second counter'; then exit 1; fi
cmp "$folder/Widget.qml" "$clone/Widget.qml"
[[ $(widget add frame-counter .2 .4 gamebar) == frame-counter ]]
widget change frame-counter pin true frame-counter through true frame-counter width 310
[[ $(widget copy frame-counter DP-1) == frame-counter-2 ]]
jq -e '.[1] | .screen == "DP-1" and .set.width == 310 and (.pin or .through | not)' "$layout" >/dev/null
widget reset frame-counter-2 width
jq -e '.[1].set == {} and .[0].set.width == 310' "$layout" >/dev/null
widget undo
jq -e '.[1].set.width == 310' "$layout" >/dev/null
widget redo
jq -e '.[1].set == {}' "$layout" >/dev/null
cp "$layout" "$box/good"
if widget change frame-counter x .9 frame-counter width '"no"'; then exit 1; fi
cmp "$layout" "$box/good"
if widget add clock NaN .2 gamebar; then exit 1; fi
cmp "$layout" "$box/good"

# A partial save or two equal IDs must not turn into an empty or ambiguous layout.
for bad in '[' '[{"id":"a","kind":"clock"},{"id":"a","kind":"clock"}]' '[{"id":"a","kind":"clock","scale":0}]'; do
    printf '%s' "$bad" >"$layout"
    if widget add note; then exit 1; fi
    [[ $(cat "$layout") == "$bad" ]]
done
cp "$box/good" "$layout"
echo '{"api":200,"title":"Future"}' >"$folder/widget.json"
if widget check frame-counter || widget add frame-counter; then exit 1; fi
cmp "$layout" "$box/good"
widget remove frame-counter-2

# Concurrent read-modify-write must produce distinct IDs and undo steps.
pids=()
for _ in {1..12}; do widget add note >/dev/null & pids+=("$!"); done
for pid in "${pids[@]}"; do wait "$pid"; done
widget list --json | jq -e 'length == 13 and (map(.id) | unique | length) == 13' >/dev/null
widget set note text 123
jq -e '.[1].set.text == "123"' "$layout" >/dev/null
widget undo
widget undo
jq -e 'length == 12 and .[1].set == {}' "$layout" >/dev/null
"$DEN" set desktop:motion false
if widget undo; then exit 1; fi
jq -e 'length == 12' "$layout" >/dev/null
echo 'Widget CLI checks passed'
