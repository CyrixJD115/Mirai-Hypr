#!/bin/bash
# Runs Hyprland + the vortex plugin inside an invisible KWin, with a private
# D-Bus and runtime folder, so the real session is never touched.
# usage: [DUMP=1] [TEST_BLUR=1] tests/nested.sh <output dir>
# DUMP=1 saves every frame for sheet.py; it skews the GPU timings.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
if [ -z "${INNER:-}" ]; then
    OUT=$(realpath -m "$1"); mkdir -p "$OUT/frames"; chmod 700 "$OUT"
    RT=$(mktemp -d "$OUT/rt.XXXX")
    # Hide the NVIDIA card, so timings are for the GPU the desktop really uses.
    HIDE=(); for n in /dev/nvidia* $(readlink -e /dev/dri/by-path/pci-0000:01:00.0-{card,render}); do [ -c "$n" ] && HIDE+=(--bind /dev/null "$n"); done
    # test.lua also sources ~/.config/hypr/den.lua for the shell suite. Keep
    # installed plugins and their crash markers out of this standalone run.
    exec bwrap --dev-bind / / "${HIDE[@]}" --tmpfs "$HOME/.config/hypr" --bind "$RT" "/run/user/$UID" --unshare-pid --proc /proc --die-with-parent \
        --setenv INNER 1 --setenv OUT "$OUT" --setenv XDG_RUNTIME_DIR "/run/user/$UID" \
        dbus-run-session -- "$0" 2>"$OUT/stderr.log"
fi
unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE
export LIBVA_DRIVER_NAME=iHD
kwin_wayland --virtual --width 1920 --height 1080 --no-lockscreen --no-global-shortcuts --socket wl-host >"$OUT/kwin.log" 2>&1 & K=$!
for _ in $(seq 60); do [ -S "$XDG_RUNTIME_DIR/wl-host" ] && break; sleep .1; done
${DUMP:+env FURARCHY_VORTEX_DUMP="$OUT/frames"} env WAYLAND_DISPLAY=wl-host Hyprland --config "$ROOT/tests/test.lua" >"$OUT/hypr.log" 2>&1 & H=$!
for _ in $(seq 60); do HYPRLAND_INSTANCE_SIGNATURE=$(ls "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -1); export HYPRLAND_INSTANCE_SIGNATURE; hyprctl version >/dev/null 2>&1 && break; sleep .1; done
SO=$ROOT/plugins/vortex/build/furarchy-vortex.so
FAIL=0
check() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; FAIL=1; fi; }
alive() { kill -0 $H 2>/dev/null && hyprctl version >/dev/null 2>&1; }
count() { hyprctl clients | grep -c '^Window'; }
open() { hyprctl dispatch "hl.dsp.exec_cmd('kitty --config NONE -o background=#081020 -o foreground=#00E0F0 -o font_size=13 -o cursor_blink_interval=0 -o confirm_os_window_close=0 sh -c \"ls -la --color=always /usr/bin | head -200; sleep 99\"')" >/dev/null; }
# No seat here, so nothing is ever focused: close the newest window by address.
close() { hyprctl dispatch "hl.dsp.window.close({ window = 'address:0x$(hyprctl clients | awk '/^Window/{a=$2} END{print a}')' })" >/dev/null; }

check "plugin loads" '[ "$(hyprctl plugin load $SO)" = ok ]'
open; sleep 1.6
check "window opened" '[ $(count) = 1 ]'
check "opening was drawn" 'hyprctl vortex | grep -qE "draws: +[1-9]"'
check "effect ends by itself" 'hyprctl vortex | grep -q "0 opening, 0 closing"'
A=$(hyprctl vortex | grep draws); sleep .7
check "idle desktop draws nothing" '[ "$A" = "$(hyprctl vortex | grep draws)" ]'
open; open; sleep 1.6; close; sleep .15
check "closing is animating" 'hyprctl vortex | grep -q "1 closing"'
sleep 1
check "window closed" '[ $(count) = 2 ]'
check "closing ends by itself" 'hyprctl vortex | grep -q "0 opening, 0 closing"'
hyprctl vortex
for style in 10 11 12 13; do
    hyprctl eval "hl.config({plugin={vortex={open_style=$style,close_style=$style}}})" >/dev/null
    hyprctl vortex reset >/dev/null
    open; sleep 1.5
    check "effect $style opens" '[ $(count) = 3 ] && hyprctl getoption plugin:vortex:open_style | grep -qE "^int: +$style$" && hyprctl vortex | grep -qE "draws: +[1-9]"'
    hyprctl vortex reset >/dev/null
    close; sleep .7
    check "effect $style closes" '[ $(count) = 2 ] && hyprctl getoption plugin:vortex:close_style | grep -qE "^int: +$style$" && hyprctl vortex | grep -qE "draws: +[1-9]" && hyprctl vortex | grep -q "0 opening, 0 closing"'
    hyprctl vortex | grep 'GPU per draw'
done
hyprctl eval 'hl.config({animations={enabled=false}})' >/dev/null
hyprctl vortex reset >/dev/null
open; sleep .8
check "global animation switch skips opening" '[ $(count) = 3 ] && hyprctl vortex | grep -qE "draws: +0 "'
close; sleep .5
check "global animation switch skips closing" '[ $(count) = 2 ] && hyprctl vortex | grep -qE "draws: +0 "'
hyprctl eval 'hl.config({animations={enabled=true},plugin={vortex={open_style=10,close_style=13,open_ms=4000,close_ms=2000}}})' >/dev/null
open; sleep 1
check "long opening in progress" 'hyprctl vortex | grep -q "1 opening"'
close; sleep .9
check "interrupted opening reverses only the part already shown" '[ $(count) = 2 ] && hyprctl vortex | grep -q "0 opening, 0 closing"'
# Frame rates: draws while one window opens for two seconds.
draws() { hyprctl vortex | awk '/draws:/{print $2}'; }
# Only the effect may draw: count its last second and a half, once Hyprland's
# own animations and the terminal's first lines are over.
rate() { open; sleep .9; hyprctl vortex reset >/dev/null; sleep 1.5; R=$(draws); sleep .4; close; sleep .8; }
hyprctl eval 'hl.config({plugin={vortex={open_style=10,close_style=13,open_ms=2600,close_ms=300}}})' >/dev/null
rate; ALL=$R
hyprctl eval 'hl.config({plugin={vortex={fps=20}}})' >/dev/null; rate; TWENTY=$R
hyprctl vortex tune 50 plain >/dev/null; rate; TEN=$R
echo "draws in 1.5 seconds: all $ALL, 20 fps $TWENTY, tuned to half $TEN"
check "a frame rate is kept" '[ $TWENTY -ge 24 ] && [ $TWENTY -le 36 ] && [ $ALL -ge 75 ]'
check "the tuner halves it and drops detail" '[ $TEN -ge 11 ] && [ $TEN -le 20 ] && hyprctl vortex | grep -q "tuned to 50%, without fine detail" && hyprctl vortex | grep -qE "\([1-9][0-9]* simplified"'
hyprctl reload >/dev/null; sleep .3
check "a reload keeps what the tuner said" 'hyprctl vortex | grep -q "tuned to 50%"'
hyprctl eval 'hl.config({plugin={vortex={fps=0,open_ms=2600,close_ms=300}}})' >/dev/null
hyprctl vortex tune 20 full 20 8 >/dev/null
rate
echo "draws in 1.5 seconds at 20% of 20 fps, with an 8 fps floor: $R"
check "cap and floor also apply at display refresh" '[ $R -ge 9 ] && [ $R -le 16 ]'
hyprctl vortex tune 0 full >/dev/null
hyprctl vortex reset >/dev/null
open; sleep .8; close; sleep .7
check "zero does not start effects" '[ $(draws) = 0 ] && [ $(count) = 2 ]'
hyprctl vortex tune 100 full >/dev/null
check "and it can be taken back" 'hyprctl vortex | grep -q "tuned to 100%$"'
hyprctl eval 'hl.config({plugin={vortex={fps=0,open_style=7,close_style=7,open_ms=640,close_ms=420}}})' >/dev/null
for _ in 1 2 3 4 5 6; do open; sleep .12; close; sleep .08; done; sleep 1.5
check "survives rapid open/close" alive
hyprctl eval 'hl.config({plugin={vortex={budget_us=0}}})' >/dev/null; hyprctl vortex reset >/dev/null; open; sleep 1.2
check "simplifies when over budget" 'hyprctl vortex | grep -qE "\([1-9][0-9]* simplified"'
open; sleep .3; close; sleep .1
check "unloads mid-animation" '[ "$(hyprctl plugin unload $SO)" = ok ]'
sleep .6; open; sleep .5; close; sleep .5
check "alive after unload" alive
check "reloads" '[ "$(hyprctl plugin load $SO)" = ok ]'
open; sleep 1; check "works after reload" 'hyprctl vortex | grep -qE "draws: +[1-9]"'
check "no config errors" '[ -z "$(hyprctl configerrors | tr -d "[:space:]")" ]'
kill $H; sleep .5; kill $K; wait
grep -hoE 'opening node .*' "$XDG_RUNTIME_DIR"/hypr/*/hyprland.log | sort -u
exit $FAIL
