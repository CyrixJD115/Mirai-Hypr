#!/bin/bash
# Photographs `den fetch` in Kitty for every theme, and checks what other
# terminals get. Runs in an invisible Hyprland with a profile of its own.
# usage: tests/fetch.sh <new output dir>
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
if [ -z "${INNER:-}" ]; then
    OUT=$(realpath -m "${1:?usage: tests/fetch.sh <new output dir>}")
    [ -e "$OUT" ] && { echo "$OUT is there already: use a fresh one" >&2; exit 1; }
    mkdir -p "$OUT/home/.config/hypr" "$OUT/home/.config/furarchy"; RT=$(mktemp -d "$OUT/rt.XXXX")
    HIDE=(); for n in /dev/nvidia*; do [ -c "$n" ] && HIDE+=(--bind /dev/null "$n"); done
    exec bwrap --dev-bind / / "${HIDE[@]}" --bind "$RT" "/run/user/$UID" --unshare-pid --proc /proc --die-with-parent \
        --setenv INNER 1 --setenv OUT "$OUT" --setenv HOME "$OUT/home" --setenv XDG_RUNTIME_DIR "/run/user/$UID" \
        --unsetenv XDG_CONFIG_HOME --unsetenv XDG_STATE_HOME --unsetenv XDG_DATA_HOME --unsetenv XDG_CACHE_HOME --unsetenv NO_COLOR \
        dbus-run-session -- "$0" 2>"$OUT/stderr.log"
fi
export XDG_CONFIG_HOME="$HOME/.config" # fastfetch does not go by HOME
export PATH="$ROOT/apps/target/release:$PATH" FURARCHY_SHELL="$ROOT/shell"
FAIL=0
check() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; FAIL=1; fi; }
SETTINGS="$HOME/.config/furarchy/hypr-shell.json" LOOK="$HOME/.config/fastfetch/config.jsonc"
esc=$(printf '\033')

# Text: no colours in a file, the active theme without a name, options passed on.
echo '{"theme":"furarchy-navy"}' >"$SETTINGS"
den fetch >"$OUT/navy.txt"
check "a file gets plain text" '! grep -q "$esc" "$OUT/navy.txt" && grep -q "N A V Y" "$OUT/navy.txt"'
check "another theme on request" 'den fetch synth | grep -q "S Y N T H"'
check "options reach fastfetch" '[ "$(den fetch --logo none -s kernel | wc -l)" = 1 ]'
check "unknown themes are named" 'den fetch nonsense 2>&1 | grep -q "no theme .nonsense."'
check "NO_COLOR in a terminal" '! NO_COLOR=1 script -qec "den fetch" /dev/null | grep -qF "$esc[1;38;2"'

# Plain fastfetch only when asked, and back again.
mkdir -p "${LOOK%/*}"; echo '// my own' >"$LOOK"
den dress; check "off keeps their config" '[ "$(cat "$LOOK")" = "// my own" ]'
den set desktop:dressFetch true
check "on follows the theme" 'script -qec "fastfetch" /dev/null | grep -q "Navy"'
den theme ember
check "and the next one" 'script -qec "fastfetch" /dev/null | grep -q "Ember"'
den set desktop:dressFetch false
check "off brings theirs back" '[ "$(cat "$LOOK")" = "// my own" ]'

unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE
kwin_wayland --virtual --width 1920 --height 1080 --no-lockscreen --no-global-shortcuts --socket wl-host >"$OUT/kwin.log" 2>&1 & K=$!
for _ in $(seq 150); do [ -S "$XDG_RUNTIME_DIR/wl-host" ] && break; sleep .1; done
WAYLAND_DISPLAY=wl-host Hyprland --config "$ROOT/tests/test.lua" >"$OUT/hypr.log" 2>&1 & H=$!
for _ in $(seq 150); do HYPRLAND_INSTANCE_SIGNATURE=$(ls "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -1); export HYPRLAND_INSTANCE_SIGNATURE; hyprctl version >/dev/null 2>&1 && break; sleep .1; done
export WAYLAND_DISPLAY=$(ls "$XDG_RUNTIME_DIR" | grep -E '^wayland-[0-9]+$' | head -1)
photo() { # name, theme, columns, a command before
    local bg; bg=$(sed -n 's/^background = "\(.*\)"/\1/p' "$ROOT/themes/$2/colors.toml")
    kitty --config NONE -o "font_family=JetBrainsMono Nerd Font" -o font_size=12 -o "modify_font=cell_height 108%" -o "background=$bg" -o remember_window_size=no \
        -o "initial_window_width=${3}c" -o initial_window_height=44c -o confirm_os_window_close=0 -o cursor_blink_interval=0 \
        bash --norc -c "${4:-}den fetch ${2#furarchy-}; sleep 60" & local P=$!
    sleep 1.6; grim "$OUT/$1.png"; kill $P; wait $P 2>/dev/null; sleep .4
}
for t in "$ROOT"/themes/*/; do t=$(basename "$t"); photo "$t" "$t" 120; done
photo narrow mirai 72 "stty cols 72; " # the window itself is tiled
echo '{"theme":"mirai","hologram":false}' >"$SETTINGS"
photo plain mirai 120
kill $H $K
exit $FAIL
