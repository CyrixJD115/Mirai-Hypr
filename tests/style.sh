#!/usr/bin/env bash
# The desktop from modern to futuristic: photographs it at every named place, at
# half without glow, without motion and with corner brackets, and holds what
# core/Style.qml says against den_core::style.
# usage: tests/style.sh <new output directory> [place…]
if [[ -z ${INNER:-} ]]; then
    set -euo pipefail
    cd "$(dirname "$0")/.."
    out=$(realpath -m "${1:?usage: tests/style.sh <new output directory> [place…]}"); shift
    test ! -e "$out"
    mkdir -p "$out/profile"/{.config/furarchy,.cache/quickshell/notifications,.local/state}
    export CARGO_HOME="${CARGO_HOME:-$HOME/.cargo}" RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}"
    export HOME="$out/profile" PLACES="${*:-0 12 25 38 50 62 75 88 100}" PROBE="${PROBE-1}"
    unset XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME XDG_CACHE_HOME AUDIO
    echo '[]' > "$HOME/.cache/quickshell/notifications/notifications.json"
    cat > "$HOME/.config/furarchy/widgets.json" <<'JSON'
[{"id":"clock","kind":"clock","screen":"","set":{},"x":0.2,"y":0.32,"scale":1,"opacity":1,"turn":0,"tone":"accent","back":"none"},
 {"id":"meters","kind":"meters","screen":"","set":{},"x":0.13,"y":0.66,"scale":1,"opacity":1,"turn":0,"tone":"accent","back":"glass"},
 {"id":"calendar","kind":"calendar","screen":"","set":{},"x":0.36,"y":0.66,"scale":1,"opacity":1,"turn":0,"tone":"accent","back":"glass"}]
JSON
    # As an older profile has it: the one font of before, written out.
    cat > "$out/shell.json" <<'JSON'
{"appearance":{"fonts":{"main":"JetBrainsMono Nerd Font","title":"JetBrainsMono Nerd Font","numbers":"JetBrainsMono Nerd Font","reading":"JetBrainsMono Nerd Font"}},
 "island":{"enable":true,"replaceBarMiddle":false,"screens":"all"},"dock":{"enable":true,"hide":"never"},"policies":{"ai":1,"weeb":0},"updates":{"enableCheck":false}}
JSON
    echo '{"startup":"none","voice":"off","sounds":false,"ambient":false,"tuner":false,"motion":true}' > "$out/desktop.json"
    # What the shell makes of these is held against the programs below.
    python3 -I - "$out" <<'PY'
import json, sys
cases = [{"holoStyle": p} for p in range(0, 101)]
cases += [{"hologram": h, "holoReveal": r} for h in (True, False) for r in ("auto", "unfold", "scan", "fade")]
cases += [{"holoStyle": 100, "styleType": 0, "styleShape": 25, "holoGlow": 0.5, "holoDots": False}, {"holoStyle": 0, "styleGrid": 62.5, "styleGlass": 90, "styleLight": 33, "styleMotion": 57, "holoLine": 2, "holoFrame": "ticks"},
          {"holoStyle": 20, "holoReveal": "unfold", "holoDuration": 900, "holoFrame": "heavy"}, {"holoStyle": 50, "hologram": False, "holoDuration": 120}, {"hologram": True, "styleType": 10}]
open(sys.argv[1] + "/cases.json", "w").write(json.dumps(cases))
PY
    mkdir -p "$out/probe-config"
    cp -r "${SHELL_DIR:-shell}" "$out/probe"
    cp tests/style.qml "$out/probe/shell.qml"
    touch "$out/probe.log"
    DESKTOP_JSON="$out/desktop.json" SHELL_JSON="$out/shell.json" PART=run RUN='(set -e; source "$ROOT/tests/style.sh")' tests/shell.sh "$out"
    grep -q 'Every place was seen' "$out/run.log"
    # A new profile has no states and no notes yet.
    if grep -E 'WARN scene:|WARN: |TypeError:|ReferenceError:|Binding loop|[Ff]ailed to (load|create).*shader|ShaderEffect' "$out/shell.log" "$out/probe.log" | grep -v 'File does not exist'; then exit 1; fi

    # The same numbers for the shell and the programs.
    if [[ -z $PROBE ]]; then exit; fi
    (cd apps && cargo run -q --offline -p den-core --example style) < "$out/cases.json" > "$out/programs.json"
    python3 -I - "$out" <<'PY'
import json, sys
out = sys.argv[1]
cases, programs = (json.load(open(f"{out}/{n}.json")) for n in ("cases", "programs"))
shell = [json.loads(l.split("STYLE ", 1)[1]) for l in open(out + "/probe.log") if "STYLE {" in l]
assert len(shell) == len(cases) == len(programs), (len(shell), len(cases), len(programs))
def differ(a, b): return abs(a - b) > 1e-6 if isinstance(a, (int, float)) and not isinstance(a, bool) else a != b
bad = [(c, k, s[k], p.get(k)) for c, s, p in zip(cases, shell, programs) for k in s if differ(s[k], p.get(k))]
for b in bad[:20]: print("differs:", *b)
assert not bad
print("The shell and the programs say the same in", len(cases), "cases")
PY
    exit
fi

[[ ${FURARCHY_QUIET:-} == 1 && $HOME == "$OUT/profile" && -S $XDG_RUNTIME_DIR/wl-host ]] || return 2
hyprctl eval 'hl.config({debug={suppress_errors=true}})'
if [[ -n $PROBE ]]; then
    XDG_CONFIG_HOME=$OUT/probe-config STYLE_CASES=$OUT/cases.json timeout 40 qs -p "$OUT/probe" --no-color > "$OUT/probe.log" 2>&1 & probe=$!
    for _ in {1..200}; do if grep -q 'STYLE done' "$OUT/probe.log"; then break; fi; sleep .2; done
    kill $probe 2>/dev/null || true
    grep -q 'STYLE done' "$OUT/probe.log"
fi
file=$HOME/.config/furarchy/hypr-shell.json
put() { jq "$1" "$file" > "$file.new" && mv "$file.new" "$file"; sleep .7; }
# A busy computer needs a while to draw a sidebar for the first time: wait until the
# shell has nothing more to do, and not for a time.
calm() {
    local was now quiet=0
    sleep "${1:-1}"
    was=$(awk '{print $14+$15}' "/proc/$Q/stat")
    for _ in {1..40}; do
        sleep .25
        now=$(awk '{print $14+$15}' "/proc/$Q/stat")
        if (( now - was <= 3 )); then quiet=$((quiet + 1)); else quiet=0; fi
        if (( quiet >= 3 )); then return; fi
        was=$now
    done
}
photograph() {
    notify-send -a Discord -t 60000 "Someone pounced" "Are you coming to the den tonight?"
    sleep .3; notify-send -a Battery -u critical -t 60000 "Low battery" "14% left. Find a charger."
    calm; shot "desk-$1" 0
    press furarchy:control; calm; shot "side-$1" 0; ui ui close; sleep .5
    press furarchy:launcher; calm; shot "launcher-$1" 0; ui ui close; sleep .4
    press furarchy:themes; calm; shot "themes-$1" 0; ui ui close; sleep .4
    hyprctl dispatch 'hl.dsp.focus({ workspace = 1 })' >/dev/null
}
# The brackets and the like are choices on top, kept apart from the places.
for at in $PLACES; do put ".holoStyle = $at"; photograph "$at"; done
if [[ $PLACES == *50* ]]; then
    put '.holoStyle = 50 | .holoGlow = 0'; photograph 50-dark
    put '.holoGlow = 1 | .motion = false'; photograph 50-still
    put '.motion = true | .holoFrame = "ticks"'; photograph 50-ticks
    put '.holoFrame = "fine"'
fi
echo 'Every place was seen'
