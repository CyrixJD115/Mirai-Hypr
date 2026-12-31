#!/bin/bash
# After building Den in release mode: tests/gaming.sh build/test-gaming
# WITH_VULKAN=1 also exercises a live MangoHud overlay on vkcube.
set -euo pipefail
if [[ ${1:-} != --inside ]]; then
    cd "$(dirname "$0")/.."
    out=$(realpath -m "${1:?pass a new output directory}")
    test -x apps/target/release/den
    mkdir -m700 "$out"
    # Start tests/shell.sh with an empty home, including MangoHud and reactions.
    export HOME="$out/user"
    export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
    export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
    mkdir -p "$XDG_CONFIG_HOME/MangoHud" "$HOME/bin"
    echo 'fps_limit=99' >"$XDG_CONFIG_HOME/MangoHud/MangoHud.conf"
    # Fail if a regression tries to switch profiles, without reaching the daemon.
    printf '%s\n' '#!/bin/bash' 'case "$1" in set|launch) echo "$@" >>"$OUT/power-change";; esac' 'exit 1' >"$HOME/bin/powerprofilesctl"
    chmod +x "$HOME/bin/powerprofilesctl"
    echo '{"startup":"none","voice":"off","gameProfile":"system","gameBattery":"same","gameMode":true,"gameEffects":true}' >"$out/desktop.json"
    echo '{"overlay":{"compact":true},"policies":{"ai":1,"weeb":0},"updates":{"enableCheck":false}}' >"$out/shell.json"
    unset INNER AUDIO MANGOHUD MANGOHUD_CONFIG MANGOHUD_CONFIGFILE MANGOHUD_FPS_LIMIT
    PATH="$HOME/bin:$PATH" DISABLE_LSFGVK=1 FURARCHY_CODEX_PORT=0 PART=run \
        DESKTOP_JSON="$out/desktop.json" SHELL_JSON="$out/shell.json" \
        RUN='ROOT="$ROOT" bash "$ROOT/tests/gaming.sh" --inside' timeout 150 tests/shell.sh "$out"
    grep -q 'Gaming checks passed' "$out/run.log"
    exit
fi

[[ $INNER == 1 && $FURARCHY_QUIET == 1 && $HOME == "$OUT/user" ]]
[[ "$XDG_CONFIG_HOME/furarchy" -ef "$OUT/home/.config/furarchy" ]]
[[ "$XDG_STATE_HOME/furarchy" -ef "$OUT/home/.local/state/furarchy" ]]
den="$ROOT/apps/target/release/den"
hud="$XDG_STATE_HOME/furarchy/game-hud.conf"
trap 'echo "Failed at line $LINENO: $BASH_COMMAND"' ERR
eventually() {
    for _ in {1..80}; do
        if "$@"; then return 0; fi
        sleep .1
    done
    echo "Timed out waiting for $*"
    "$den" game --json
    return 1
}
game_set() { "$den" set "desktop:game$1" "$2"; }
option() { hyprctl -j getoption "$1" | jq -e "$2" >/dev/null; }
active() { hyprctl -j activewindow | jq -e --arg c "$1" '.class == $c' >/dev/null; }
reduced() { option animations:enabled '.bool == false' && option general:gaps_in '.css == "0 0 0 0"'; }
restored() { option animations:enabled '.bool == true' && option general:gaps_in '.css == "7 8 6 9"'; }

# Command arguments must survive Den's own --json parsing and shell punctuation.
if "$den" game run -- 2>"$OUT/empty-command.log"; then exit 1; fi
[[ $("$den" game run -- printf '%s|' --json 'a b' '$HOME' ';' '') == '--json|a b|$HOME|;||' ]]
if game_set Profile extreme 2>/dev/null || game_set Fps 0 2>/dev/null || game_set Fps 1001 2>/dev/null ||
   game_set Curve '[[70,80],[70,50]]' 2>/dev/null; then
    echo 'Accepted an invalid gaming setting'
    exit 1
fi
game_set Cap half
game_set Hud fps
"$den" game --json | tee "$OUT/status.json" | jq -e '
    .enabled and .profile == "system" and .hud == "fps" and
    .limit_fps == (.system.monitors[] | select(.focused) | .hz / 2 | round)'
eventually grep -Fxq "fps_limit=$(jq .limit_fps "$OUT/status.json")" "$hud"
eventually grep -Fxq fps_only=1 "$hud"
if command -v mangohud >/dev/null; then
    [[ $("$den" game run -- printenv MANGOHUD_CONFIGFILE) == "$hud" ]]
fi
if [[ ${WITH_VULKAN:-0} == 1 ]]; then
    # tests/shell.sh masks the NVIDIA devices. Skip their ICD as well.
    export VK_LOADER_DRIVERS_DISABLE='*nvidia*'
    ulimit -c 0
    "$den" game run -- vkcube --wsi wayland >"$OUT/vkcube.log" 2>&1 &
    cube=$!
    sleep 2
    kill -0 "$cube"
    grim "$OUT/fps.png"
fi
game_set Fps 25
game_set Cap custom
game_set Hud detail
eventually grep -Fxq fps_limit=25 "$hud"
eventually grep -Fxq frame_timing=1 "$hud"
if [[ -n ${cube:-} ]]; then
    sleep 2
    grim "$OUT/detail.png"
    kill "$cube"
fi
game_set Cap off
game_set Hud off
eventually grep -Fxq no_display=1 "$hud"
eventually grep -Fxq fps_limit=0 "$hud"

# Change settings without a focus event. Preserve unrelated runtime changes.
hyprctl eval 'hl.config({animations={enabled=true},general={gaps_in={left=9,right=8,top=7,bottom=6}}})'
restored
kitty --config NONE --class steam_app_1234 --title Gaming --start-as=fullscreen sleep 60 >"$OUT/steam.log" 2>&1 &
steam=$!
eventually active steam_app_1234
eventually reduced
"$den" game --json | jq -e '.game == "Gaming" and .profile == "system"'
hyprctl eval 'hl.config({decoration={rounding=17}})'
game_set Mode false
eventually restored
option decoration:rounding '.int == 17'
game_set Mode true
eventually reduced
# A fixed curve makes this independent of the machine's temperature.
# The regular limit still applies on systems without a CPU sensor.
game_set Curve '[[0,50]]'
game_set Thermal true
game_set Fps 60
game_set Cap custom
if "$den" game --json | jq -e '.system.cpu_c != null' >/dev/null; then
    eventually grep -Fxq fps_limit=30 "$hud"
fi
game_set Thermal false
eventually grep -Fxq fps_limit=60 "$hud"
game_set Effects false
eventually restored
game_set Effects true
eventually reduced
game_set Ignore steam_app_1234
eventually restored
"$den" game --json | jq -e '.game == null'
kill "$steam"

game_set Apps native_test
kitty --config NONE --class native_test --title Native sleep 60 >"$OUT/native.log" 2>&1 &
native=$!
eventually active native_test
"$den" game --json | jq -e '.game == null'
game_set Windowed true
eventually reduced
kill "$native"
eventually restored

"$den" legacy Gaming >"$OUT/den.log" 2>&1 &
window=$!
eventually active den
sleep 2
grim "$OUT/gaming.png"
qs -p "$FURARCHY_SHELL" ipc call overlay toggle
overlay() { hyprctl layers | grep -q 'quickshell:overlay'; }
eventually overlay
sleep 1
grim "$OUT/overlay.png"
kill "$window"
[[ ! -e $OUT/power-change && $(<"$XDG_CONFIG_HOME/MangoHud/MangoHud.conf") == fps_limit=99 ]]
[[ -z $(hyprctl configerrors | tr -d '[:space:]') ]]
if grep -E 'TypeError:|ReferenceError:|Binding loop' "$OUT/shell.log"; then exit 1; fi
echo 'Gaming checks passed'
