#!/bin/bash
# Puts Mirai's hologram on a real kitty and takes it off again, in an invisible
# Hyprland with a profile of its own. Look at the pictures.
# usage: tests/kitty-holo.sh <new output dir> [styles]   with it: only the ways to write and the patterns
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
if [ -z "${INNER:-}" ]; then
    OUT=$(realpath -m "${1:?usage: tests/kitty-holo.sh <new output dir>}")
    [ -e "$OUT" ] && { echo "$OUT is there already: use a fresh one" >&2; exit 1; }
    mkdir -p "$OUT/home/.config/"{hypr,furarchy,kitty} "$OUT/home/.local/state/furarchy/current/theme"; RT=$(mktemp -d "$OUT/rt.XXXX"); chmod 700 "$RT"
    HIDE=(); for n in /dev/nvidia*; do [ -c "$n" ] && HIDE+=(--bind /dev/null "$n"); done
    exec bwrap --dev-bind / / "${HIDE[@]}" --bind "$RT" "/run/user/$UID" --unshare-pid --proc /proc --die-with-parent \
        --setenv INNER 1 --setenv OUT "$OUT" --setenv HOME "$OUT/home" --setenv XDG_RUNTIME_DIR "/run/user/$UID" \
        --unsetenv XDG_CONFIG_HOME --unsetenv XDG_STATE_HOME --unsetenv XDG_DATA_HOME --unsetenv XDG_CACHE_HOME --unsetenv KITTY_CONFIG_DIRECTORY \
        dbus-run-session -- "$0" "$@" 2> >(grep -v "Got interface" >"$OUT/stderr.log")
fi
export PATH="$ROOT/apps/target/release:$PATH" FURARCHY_SHELL="$ROOT/shell"
unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE KITTY_WINDOW_ID KITTY_PID KITTY_LISTEN_ON KITTY_INSTALLATION_DIR
FAIL=0
check() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; FAIL=1; fi; }
C="$HOME/.config/kitty"
echo '{"theme":"mirai"}' >"$HOME/.config/furarchy/hypr-shell.json"
printf 'font_family JetBrainsMono Nerd Font\nfont_size 12\nbackground #0D162C\nbackground_opacity 0.8\nwindow_padding_width 14\nremember_window_size no\ninitial_window_width 1000\ninitial_window_height 560\nallow_remote_control yes\nlisten_on unix:%s/k\nconfirm_os_window_close 0\ncustom_shaders cursor-trail-blaze' "$XDG_RUNTIME_DIR" >"$C/kitty.conf"
cp "$C/kitty.conf" "$OUT/before.conf"
kwin_wayland --virtual --width 1280 --height 720 --no-lockscreen --no-global-shortcuts --socket wl-host >"$OUT/kwin.log" 2>&1 & K=$!
for _ in $(seq 150); do [ -S "$XDG_RUNTIME_DIR/wl-host" ] && break; sleep .1; done
WAYLAND_DISPLAY=wl-host Hyprland --config "$ROOT/tests/test.lua" >"$OUT/hypr.log" 2>&1 & H=$!
for _ in $(seq 150); do HYPRLAND_INSTANCE_SIGNATURE=$(ls "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -1); export HYPRLAND_INSTANCE_SIGNATURE; hyprctl version >/dev/null 2>&1 && break; sleep .1; done
export WAYLAND_DISPLAY=$(ls "$XDG_RUNTIME_DIR" | grep -E '^wayland-[0-9]+$' | head -1)
hyprctl eval 'hl.window_rule({ name = "k", match = { class = "^kitty$" }, float = true, center = true })' >/dev/null
K1() { kitty @ --to "unix:$(ls "$XDG_RUNTIME_DIR"/k-* | head -1)" "$@"; }
# The longest that kitty lets everybody wait while den does something, in ms.
waits() {
    local most=0 t d; "$@" & local w=$!
    while kill -0 $w 2>/dev/null; do t=$EPOCHREALTIME; K1 ls >/dev/null; d=$(((${EPOCHREALTIME/./} - ${t/./}) / 1000)); [ $d -gt $most ] && most=$d; done
    wait $w; ms=$most
}
kitty bash --norc >"$OUT/kitty.log" 2>&1 & P=$!
for _ in $(seq 100); do K1 ls >/dev/null 2>&1 && break; sleep .1; done
K1 send-text 'PS1="~ > "; clear; ls --color /usr/share | head -60 | column\r'; sleep 6.5
grim "$OUT/1-before.png"
waits sleep 1; base=$ms
waits den set desktop:kittyHolo true
check "kitty hardly waits for its shader ($ms ms, else $base)" '[ "$ms" -lt 700 ]'
grim "$OUT/2-on.png"
check "with the shader of the user's own" 'grep -q "^custom_shaders den-holo-[0-9a-f]* cursor-trail-blaze$" "$C/den-holo.conf"'
if [ "${2:-}" = styles ]; then
    for s in typewriter bar cipher glitch; do
        den set desktop:kittyStyle $s; K1 send-text 'clear; sleep .5; ls --color /usr/share | head -60 | column\r'; sleep .75; grim "$OUT/style-$s.png"; sleep .6
    done
    den set desktop:kittyBack hexagons; den set desktop:kittyErase 1; K1 send-text 'clear\r'; sleep .12; grim "$OUT/style-erased.png"
    check "every style and pattern reaches it" 'grep -q "STYLE 4" "$C"/shaders/den-holo-*.pipeline && grep -q "BACK 2" "$C"/shaders/den-holo-*.pipeline && grep -q "ERASE 1.000" "$C"/shaders/den-holo-*.pipeline'
    check "kitty has nothing to complain about" '! grep -iE "custom shader|slang|bad config" "$OUT/kitty.log"'
    kill $P $H; sleep .3; kill $K
    exit $FAIL
fi
waits den theme ember; grim "$OUT/3-ember.png"
check "another theme brings other colours ($ms ms)" 'grep -q "ACCENT float3(1.000" "$C"/shaders/den-holo-*.pipeline'
den set desktop:kittyGlow 2; waits den set desktop:kittyDots 2; grim "$OUT/4-strong.png"
check "one change after the other does not hold it up ($ms ms)" '[ "$ms" -lt 700 ]'
den set desktop:motion false; grim "$OUT/5-still.png"
check "no motion, no clocks" '! grep -q animation_start "$C"/shaders/den-holo-*.pipeline'
den set desktop:kittyGlow 1; den set desktop:kittyDots 1; den set desktop:holoStyle half; grim "$OUT/5-half.png"
check "half of the way to futuristic is half of the light" 'grep -q "FRAME 0.700" "$C"/shaders/den-holo-*.pipeline && grep -q "GLOW 0.500" "$C"/shaders/den-holo-*.pipeline'
den set desktop:holoStyle 30; check "and nothing on the modern side" 'cmp -s "$C/kitty.conf" "$OUT/before.conf"'
den set desktop:holoStyle futuristic; check "back at the end it is all there" 'grep -q "FRAME 1.000" "$C"/shaders/den-holo-*.pipeline'
waits den set desktop:hologram false; grim "$OUT/6-hologram-off.png"
check "nor does going back to their own ($ms ms)" '[ "$ms" -lt 700 ]'
check "off with the desktop's hologram" 'cmp -s "$C/kitty.conf" "$OUT/before.conf"'
den set desktop:motion true; den set desktop:hologram true; check "and back with it" 'grep -q den-holo "$C/kitty.conf"'
den set desktop:kittyHolo false; grim "$OUT/7-off.png"
# The text in the window, without its border and the cursor.
same() { awk "BEGIN { exit !($(magick "$OUT/$1.png" "$OUT/$2.png" -crop 900x300+480+290 +repage -metric RMSE -compare -format '%[distortion]' info:) < 0.004) }"; }
check "each change is seen" '! same 2-on 3-ember && ! same 3-ember 4-strong && ! same 5-still 6-hologram-off && same 1-before 7-off'
check "off gives kitty.conf back to the letter" 'cmp -s "$C/kitty.conf" "$OUT/before.conf" && [ ! -e "$C/den-holo.conf" ] && [ -z "$(ls "$C/shaders")" ]'
echo 'void broken(' >"$C/shaders/mine.slang"; cp "$C/kitty.conf" "$OUT/keep.conf"; printf '\ncustom_shaders mine\n' >>"$C/kitty.conf"; cp "$C/kitty.conf" "$OUT/mine.conf"
den set desktop:kittyHolo true 2>"$OUT/broken.log"
check "a broken shader of the user's own is said, and nothing is touched" 'grep -q "kitty:" "$OUT/broken.log" && cmp -s "$C/kitty.conf" "$OUT/mine.conf"'
check "kitty has nothing to complain about" '! grep -iE "custom shader|slang|bad config" "$OUT/kitty.log"'
kill $P $H; sleep .3; kill $K
exit $FAIL
