#!/bin/bash
# Pawprint over real screens: layers, a mouse and keys, in an invisible Hyprland with
# a profile of its own. Look at the pictures. usage: tests/real.sh PROGRAM <new output dir> [plain]
# plain: as on a computer without layer-shell-qt.
# No service of the desktop is started in it: portals hang without a real session.
# needs the test mouse: cargo build --locked --release --manifest-path tests/mouse/Cargo.toml --target-dir build/mouse
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
if [ -z "${INNER:-}" ]; then
    PROGRAM=$(realpath "$1"); OUT=$(realpath -m "${2:?usage: tests/real.sh PROGRAM <new output dir>}")
    [ -e "$OUT" ] && { echo "$OUT is there already: use a fresh one" >&2; exit 1; }
    mkdir -p "$OUT/home/.config/"{hypr,furarchy,kitty} "$OUT/home/.local/state/furarchy"; RT=$(mktemp -d "$OUT/rt.XXXX"); chmod 700 "$RT"
    echo '<busconfig><type>session</type><listen>unix:tmpdir=/tmp</listen><policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>' >"$OUT/bus.conf"
    HIDE=(); for n in /dev/nvidia*; do [ -c "$n" ] && HIDE+=(--bind /dev/null "$n"); done
    [ "${3:-}" = plain ] && HIDE+=(--tmpfs /usr/lib/qt6/qml/org/kde/layershell)
    exec bwrap --dev-bind / / "${HIDE[@]}" --bind "$RT" "/run/user/$UID" --unshare-pid --proc /proc --die-with-parent \
        --setenv INNER 1 --setenv OUT "$OUT" --setenv PROGRAM "$PROGRAM" --setenv HOME "$OUT/home" --setenv XDG_RUNTIME_DIR "/run/user/$UID" --setenv PAWPRINT_TIME 1 \
        --unsetenv XDG_CONFIG_HOME --unsetenv XDG_STATE_HOME --unsetenv XDG_DATA_HOME --unsetenv XDG_CACHE_HOME \
        dbus-run-session --config-file "$OUT/bus.conf" -- "$0" "$@" 2> >(grep -v "Got interface" >"$OUT/stderr.log")
fi
export FURARCHY_SHELL="$ROOT/shell"
unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE
FAIL=0
check() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; FAIL=1; fi; }
MOUSE=$(ls "$ROOT"/{build,../..}/mouse/release/{mouse,test-mouse,furarchy-mouse} 2>/dev/null | head -1)
echo '{"theme":"mirai","tuner":false}' >"$HOME/.config/furarchy/hypr-shell.json"
kwin_wayland --virtual --width 1920 --height 1080 --no-lockscreen --no-global-shortcuts --socket wl-host >"$OUT/kwin.log" 2>&1 & K=$!
for _ in $(seq 150); do [ -S "$XDG_RUNTIME_DIR/wl-host" ] && break; sleep .1; done
WAYLAND_DISPLAY=wl-host Hyprland --config "$ROOT/tests/test.lua" >"$OUT/hypr.log" 2>&1 & H=$!
for _ in $(seq 150); do HYPRLAND_INSTANCE_SIGNATURE=$(ls "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -1); export HYPRLAND_INSTANCE_SIGNATURE; hyprctl version >/dev/null 2>&1 && break; sleep .1; done
export WAYLAND_DISPLAY=$(ls "$XDG_RUNTIME_DIR" | grep -E '^wayland-[0-9]+$' | head -1)
hyprctl output create headless SIDE >/dev/null
hyprctl eval 'hl.monitor({ output = "SIDE", mode = "2560x1440@60", position = "1920x0", scale = 1 })' >/dev/null
sleep 1
kitty --config NONE -o background=#081020 -o foreground=#00E0F0 -o font_size=14 -o cursor_blink_interval=0 -o confirm_os_window_close=0 sh -c 'echo "The quick brown fox jumps over the lazy dog"; ls /usr/share | column; sleep 999' >/dev/null 2>&1 &
sleep 1.5
# Somewhere on the first screen, which the mouse counts as all of both.
at() { echo $(( $1 * 1920 / 4480 )) $(( $2 * 1080 / 1440 )); }
begin() { : >"$OUT/say.log"; "$PROGRAM" "$@" >>"$OUT/say.log" 2>&1 & P=$!; for _ in $(seq 100); do grep -q "drawn after" "$OUT/say.log" && break; sleep .02; done; }
over() { hyprctl layers | grep -c furarchy-pawprint; }
# Floating, and its middle is the middle of its screen.
middle() { hyprctl -j clients | jq -e --argjson m "$(hyprctl -j monitors)" '.[] | select(.class == "pawprint") | . as $c | ($m[] | select(.id == $c.monitor)) as $s
    | $c.floating and (($c.at[0] + $c.size[0] / 2 - $s.x - $s.width / 2) | fabs) < 3 and (($c.at[1] + $c.size[1] / 2 - $s.y - $s.height / 2) | fabs) < 3' >/dev/null; }
if [ "${3:-}" = plain ]; then
    begin; sleep 1; grim "$OUT/plain.png"
    check "without layers there is a window over every screen" '[ "$(hyprctl -j clients | jq "[.[] | select(.class == \"pawprint\" and .fullscreen > 0) | .monitor] | sort | unique | length")" = 2 ] && [ $(over) = 0 ]'
    "$MOUSE" drag $(at 300 200) $(at 1100 700); sleep .5; wtype -k Return; sleep 1.5; grim -o WAYLAND-1 "$OUT/plain-edit.png"
    check "and the picture comes into the editor" '[ "$(hyprctl -j clients | jq "[.[] | select(.class == \"pawprint\")] | length")" = 1 ]'
    kill $P 2>/dev/null; kill $H; sleep .3; kill $K; exit $FAIL
fi
times=(); for _ in 1 2 3 4 5; do begin; times+=("$(grep -m1 -oE 'drawn after [0-9]+' "$OUT/say.log" | cut -d' ' -f3)"); sleep .4; wtype -k Escape; sleep .5; done
cat "$OUT/say.log" >"$OUT/times.log"; echo "first frame after: ${times[*]} ms"
check "Escape leaves nothing behind" '[ $(over) = 0 ] && ! kill -0 $P 2>/dev/null && [ -z "$(ls "$XDG_RUNTIME_DIR/pawprint" 2>/dev/null | grep w-)" ]'
begin; sleep .6
echo "memory while choosing: $(awk '/^Pss:/{print int($2 / 1024)}' /proc/$P/smaps_rollup) MB"
check "a layer on every screen" '[ "$(hyprctl -j layers | jq "[.[] | [.levels[][] | select(.namespace == \"furarchy-pawprint\")] | length] | sort | unique | tostring" -r)" = "[1]" ]'
hyprctl layers >"$OUT/layers.txt"; hyprctl monitors >"$OUT/monitors.txt"; grim "$OUT/1-over.png"
"$MOUSE" hover 700 500 0.6; grim "$OUT/2-lit.png"
"$MOUSE" drag 300 200 900 600; sleep .7; grim "$OUT/3-region.png"
wtype a; sleep .2; "$MOUSE" drag 400 500 700 300; sleep .4; grim "$OUT/4-arrow.png"
wtype -k Return; sleep 1.5; grim "$OUT/5-edit.png"
check "then the picture is in a window" 'hyprctl clients | grep -q "class: pawprint" && [ $(over) = 0 ]'
wtype -k Escape; sleep .5
grep -vE " after [0-9]+ ms|host portal|^$" "$OUT/say.log" >"$OUT/wrong.log"; kill $P 2>/dev/null; sleep .4

# Dragged by its dots from one window into another one, which then has it.
magick -size 640x400 xc:'#40C080' "$OUT/green.png"; magick -size 500x300 xc:'#8040C0' "$OUT/violet.png"
hyprctl eval 'hl.window_rule({ name = "two", match = { class = "^pawprint$" }, float = true, size = "900 600" })' >/dev/null
"$PROGRAM" open "$OUT/green.png" >"$OUT/a.log" 2>&1 & A=$!; sleep 2; "$PROGRAM" open "$OUT/violet.png" >"$OUT/b.log" 2>&1 & B=$!; sleep 2.5
move() { hyprctl dispatch "hl.dsp.window.move({ window = 'pid:$1', x = $2, y = $3, relative = false })" >/dev/null; }
move $A 20 40; move $B 960 40; sleep .8; grim -o WAYLAND-1 "$OUT/drag-before.png"
# In a window of 900 by 600 the dots are here.
"$MOUSE" hold $(at $((20 + 655)) $((40 + 571))) $(at 1450 300); sleep 1.2; grim -o WAYLAND-1 "$OUT/drag-after.png"
check "a picture can be dragged into another window" '[ "$(magick "$OUT/drag-after.png" -format "%[hex:p{1300,300}]" info: | cut -c1-6)" = 40C080 ]'
grep -hE "[.]qml" "$OUT/a.log" "$OUT/b.log" >>"$OUT/wrong.log"; kill $A $B 2>/dev/null; sleep .5

hyprctl eval 'hl.window_rule({ name = "two", enabled = false, match = { class = "^pawprint$" } })' >/dev/null # from here on it is only Pawprint's own

# A film of an area, with the real recorder: the pill and the rim are never in it.
pawed() { hyprctl -j layers | jq -r --arg n "$1" '[.[] | .levels[][] | select(.namespace == $n)] | length'; }
begin record --sound none; "$MOUSE" drag $(at 300 200) $(at 1100 700); sleep .5; grim -o WAYLAND-1 "$OUT/6-film.png"
wtype -k Return; sleep 1.2; grim -o WAYLAND-1 "$OUT/7-count.png"
for _ in $(seq 60); do "$PROGRAM" record state | grep -q '"recording":true' && break; sleep .2; done; sleep 3; grim -o WAYLAND-1 "$OUT/8-filming.png"
check "the pill and the rim are layers of their own" '[ $(pawed furarchy-pawprint-pill) = 1 ] && [ $(pawed furarchy-pawprint-rim) = 1 ] && [ $(pawed furarchy-pawprint) = 0 ]'
check "it is being filmed" '"$PROGRAM" record state | grep -q "\"recording\":true"'
read -r X Y W H < <(hyprctl -j layers | jq -r '[.[] | .levels[][] | select(.namespace == "furarchy-pawprint-pill")][0] | "\(.x) \(.y) \(.w) \(.h)"')
"$MOUSE" click $(at $((X + W - 60)) $((Y + 14 + 30))); sleep 4; grim -o WAYLAND-1 "$OUT/9-reel.png"
F=$(ls "$HOME"/Videos/*.mp4 2>/dev/null | head -1)
check "Stop on the pill ends it, and the film is there" '[ -n "$F" ] && [ "$(ffprobe -v error -select_streams v -show_entries stream=width,height -of csv=p=0 "$F")" = 800,500 ]'
[ -n "$F" ] && ffmpeg -v error -ss 1 -i "$F" -frames:v 1 "$OUT/film.png"
check "the panel is a window" 'hyprctl clients | grep -q "class: pawprint" && [ $(pawed furarchy-pawprint-pill) = 0 ]'
check "in the middle of the screen, above the others" middle
grep -E "[.]qml" "$OUT/say.log" >>"$OUT/wrong.log"
kill $P 2>/dev/null; sleep .4
paws() { hyprctl -j clients | jq '[.[] | select(.class == "pawprint")] | length'; }
home() { for _ in $(seq 50); do [ "$(paws)" = 0 ] && break; sleep .1; done; "$PROGRAM" home >"$OUT/say.log" 2>&1 & P=$!; for _ in $(seq 80); do [ "$(paws)" = 1 ] && break; sleep .1; done; sleep .8; }
home; grim -o WAYLAND-1 "$OUT/9-home.png"
check "so is the start window" middle
kill $P; jq '.pawFloat = false' "$HOME/.config/furarchy/hypr-shell.json" >"$OUT/off.json" && cp "$OUT/off.json" "$HOME/.config/furarchy/hypr-shell.json"; home
check "switched off it is tiled like the others" '[ "$(hyprctl -j clients | jq -c "[.[] | select(.class == \"pawprint\") | .floating]")" = "[false]" ]'
kill $P; sleep .4; jq 'del(.pawFloat)' "$OUT/off.json" >"$HOME/.config/furarchy/hypr-shell.json"
# All of one screen: the pill has to go to the other one.
"$PROGRAM" record screen WAYLAND-1 --sound none >"$OUT/say.log" 2>&1 & P=$!; sleep 2.5
check "with one screen filmed the pill is on the other" '[ "$(hyprctl -j layers | jq -r "to_entries[] | select([.value.levels[][].namespace] | index(\"furarchy-pawprint-pill\")) | .key")" = SIDE ]'
"$PROGRAM" record stop >/dev/null 2>&1; sleep 1
check "ended by somebody else it goes quietly" '! kill -0 $P 2>/dev/null'
check "QML has nothing to complain about" '! [ -s "$OUT/wrong.log" ]'
kill $P 2>/dev/null; kill $H; sleep .3; kill $K
exit $FAIL
