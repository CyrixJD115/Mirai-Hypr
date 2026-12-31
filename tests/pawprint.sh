#!/usr/bin/env bash
# Pictures and films with Pawprint's engine in a private, invisible Hyprland with two screens, one of
# them at twice the size and higher up. Nothing of the real desktop is seen or heard, and nothing is changed.
# usage: tests/pawprint.sh <fresh output dir>
ROOT=$(cd "$(dirname "$0")/.." && pwd)
if [ -z "${INNER:-}" ]; then
    set -eu
    OUT=$(realpath -m "${1:?pass a fresh output directory}")
    test ! -e "$OUT"
    mkdir -p "$OUT/home/.config/furarchy" "$OUT/bin"
    export PAWPRINT="${PAWPRINT:-$ROOT/apps/target/debug/examples/paw}"
    test -x "$PAWPRINT" || nice cargo build --offline --manifest-path "$ROOT/apps/Cargo.toml" -p paw-core --example paw
    printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "$OUT/told"\n' > "$OUT/bin/notify-send"
    printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "$OUT/copied"; cat > "$OUT/clipboard"\n' > "$OUT/bin/wl-copy"
    chmod +x "$OUT/bin/"*
    RT=$(mktemp -d "$OUT/rt.XXXX")
    HIDE=(); for n in /dev/nvidia* $(readlink -e /dev/dri/by-path/pci-0000:01:00.0-{card,render}); do [ -c "$n" ] && HIDE+=(--bind /dev/null "$n"); done
    H=(--setenv HOME "$OUT/home"); for v in CONFIG:.config STATE:.local/state CACHE:.cache DATA:.local/share; do H+=(--setenv "XDG_${v%%:*}_HOME" "$OUT/home/${v#*:}"); done
    set +e
    # Without /dev/snd there is no microphone and no speaker to be opened.
    bwrap --dev-bind / / --tmpfs /dev/input --tmpfs /dev/snd "${HIDE[@]}" --bind "$RT" "/run/user/$UID" --unshare-pid --proc /proc --die-with-parent "${H[@]}" \
        --setenv INNER 1 --setenv OUT "$OUT" --setenv PATH "$OUT/bin:$PATH" --setenv XDG_RUNTIME_DIR "/run/user/$UID" dbus-run-session -- "$0" 2> "$OUT/stderr.log" > "$OUT/run.log"
    code=$?
    cat "$OUT/results"
    exit $code
fi

unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE
cd "$OUT" || exit 1
kwin_wayland --virtual --width 1920 --height 1080 --no-lockscreen --no-global-shortcuts --socket wl-host > kwin.log 2>&1 & K=$!
for _ in $(seq 150); do [ -S "$XDG_RUNTIME_DIR/wl-host" ] && break; sleep .1; done
WAYLAND_DISPLAY=wl-host Hyprland --config "$ROOT/tests/test.lua" > hypr.log 2>&1 & H=$!
for _ in $(seq 150); do HYPRLAND_INSTANCE_SIGNATURE=$(ls "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -1); export HYPRLAND_INSTANCE_SIGNATURE; hyprctl version > /dev/null 2>&1 && break; sleep .1; done
export WAYLAND_DISPLAY=$(ls "$XDG_RUNTIME_DIR" | grep -E '^wayland-[0-9]+$' | head -1)
{ pipewire & sleep .4; wireplumber & pipewire-pulse & } > sound.log 2>&1
FAIL=0
: > results # what else runs here writes to our output
check() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; FAIL=1; fi >> results; }
say() { echo "      $*" >> results; }
paw() { timeout 60 "$PAWPRINT" "$@"; }
lua() { hyprctl eval "$1" > /dev/null; }
dsp() { hyprctl dispatch "$1" > /dev/null; }
size() { magick identify -format '%wx%h' "$1"; }
pixel() { magick "$1" -alpha on -format "%[fx:round(255*p{$2}.r)],%[fx:round(255*p{$2}.g)],%[fx:round(255*p{$2}.b)],%[fx:round(255*p{$2}.a)]" info:; }
probe() { ffprobe -v error -select_streams "${3:-v:0}" -show_entries "$2" -of csv=p=0 "$1" | head -1; }
near() { awk -v a="$1" -v b="$2" -v by="$3" 'BEGIN { exit !(a >= b - by && a <= b + by) }'; }
seconds() { probe "$1" format=duration; }
now() { date +%s%3N; }

magick -size 200x80 xc: +noise Random noise.png; export NOISE="file://$OUT/noise.png"
hyprctl output create headless HEADLESS-2 > /dev/null
lua 'hl.monitor({ output = "HEADLESS-2", mode = "1280x720@60", position = "1920x-100", scale = 2 })'
lua 'hl.window_rule({ name = "f", match = { title = "^(Yellow|Green)$" }, float = true })'
qs -p "$ROOT/tests/pawprint" --no-color > qs.log 2>&1 & Q=$!
for _ in $(seq 100); do [ "$(hyprctl -j clients | jq length)" = 2 ] && break; sleep .1; done
sleep 1.5
at() { hyprctl -j clients | jq -r --arg t "$1" --arg k "$2" '.[] | select(.title == $t) | .[$k]'; }
G=$(at Green address); Y=$(at Yellow address)
move() { dsp "hl.dsp.window.move({ window = 'address:$1', x = $2, y = $3, relative = false })"; sleep .4; }
move "$G" 400 300; move "$Y" 500 400
dsp "hl.dsp.window.alter_zorder({ mode = 'top', window = 'address:$G' })"; sleep .4
SHOTS=$HOME/Pictures/Screenshots

# ---- what there is ----
paw things > things.json
check "screens and their scales" '[ "$(jq -c "[.screens[] | [.name, (.place | .x, .y, .w, .h | floor), (.scale | floor)]]" things.json)" = "[[\"WAYLAND-1\",0,0,1920,1080,1],[\"HEADLESS-2\",1920,-100,640,360,2]]" ]'
check "from the top down, the wallpaper last" '[ "$(jq -c "[.things[] | .title]" things.json)" = "[\"Small bar\",\"Small bar\",\"Green\",\"Yellow\",\"Desktop\",\"Desktop\"]" ]'
dsp "hl.dsp.window.alter_zorder({ mode = 'top', window = 'address:$Y' })"; sleep .3
check "what is raised comes first" '[ "$(paw things | jq -r "[.things[] | select(.sort == \"window\") | .title] | join(\" \")")" = "Yellow Green" ]'
dsp "hl.dsp.window.alter_zorder({ mode = 'top', window = 'address:$G' })"; sleep .3

# ---- pictures ----
say "every screen at once: $(paw time | tail -6 | tr '\n' ' ')"
f=$(paw all --no-window)
check "every screen, as sharp as the finest" '[ "$(size "$f")" = 5120x2360 ]'
check "nothing where no screen is" '[ "$(pixel "$f" 4000,100)" = 0,0,128,255 ] && [ "$(pixel "$f" 100,50)" = 0,0,0,0 ] && [ "$(pixel "$f" 100,1000)" = 128,0,0,255 ]'
f=$(paw screen HEADLESS-2 --no-window)
check "one screen, in its own pixels" '[ "$(size "$f")" = 1280x720 ] && [ "$(pixel "$f" 640,400)" = 0,0,128,255 ]'
f=$(paw area "1900,100 40x50" --no-window)
check "an area over two screens" '[ "$(size "$f")" = 80x100 ] && [ "$(pixel "$f" 5,50)" = 128,0,0,255 ] && [ "$(pixel "$f" 60,50)" = 0,0,128,255 ]'
f=$(paw window "$Y" --no-window --no-border)
check "a covered window alone" '[ "$(size "$f")" = 300x200 ] && [ "$(pixel "$f" 150,100)" = 192,192,0,255 ] && [ "$(pixel "$f" 0,0)" = 0,0,0,0 ]'
f=$(paw window "$Y" --no-window); cp "$f" border.png
check "with its border" '[ "$(size "$f")" = 304x204 ] && [ "$(pixel "$f" 0,0)" = 0,0,0,0 ] && [ "$(pixel "$f" 152,102)" = 192,192,0,255 ]'
f=$(paw window "$Y" --no-window --shadow); cp "$f" shadow.png
check "and a shadow" '[ "$(size "$f")" = 376x276 ] && [ "$(pixel "$f" 188,138)" = 192,192,0,255 ]'
# Where the pointer is a picture of its own, which it is on the first screen.
eval "$(hyprctl -j clients | jq -r '.[] | select(.title == "Green") | "X=\(.at[0] + 200) Z=\(.at[1] + 150)"')"
dsp "hl.dsp.cursor.move({ x = $X, y = $Z })"; sleep .3
colours() { magick "$1" -crop 30x30+198+148 +repage -unique-colors -format %w info:; }
check "with the pointer, or without" '[ "$(colours "$(paw window "$G" --no-window --no-border --pointer)")" -gt 3 ] && [ "$(colours "$(paw window "$G" --no-window --no-border)")" = 1 ]'
move "$Y" -200 950
check "a window half off the screen is whole" '[ "$(size "$(paw window "$Y" --no-window --no-border)")" = 300x200 ]'
dsp "hl.dsp.window.move({ window = 'address:$Y', workspace = 5, follow = false })"; sleep .4
check "one on another workspace too" '[ "$(size "$(paw window "$Y" --no-window --no-border)")" = 300x200 ]'
dsp "hl.dsp.window.move({ window = 'address:$Y', workspace = 2, follow = false })"; sleep .3; move "$Y" 2000 50
check "at twice the size on the other screen" '[ "$(size "$(paw window "$Y" --no-window --no-border)")" = 600x400 ]'
dsp 'hl.dsp.cursor.move({ x = 2050, y = 100 })'; sleep .2
check "what is under the pointer" '[ "$(size "$(paw pointer --no-window --no-border)")" = 600x400 ]'
move "$Y" 9000 50; t=$(now)
check "one on no screen is said to be so" 'paw window "$Y" --no-window 2>&1 | grep -q "on no screen"'
say "which took $(( $(now) - t )) ms"
f=$(paw panel "small bar" --no-window)
check "a panel" '[ "$(size "$f")" = 1920x40 ] || [ "$(size "$f")" = 1280x80 ]'
check "copied, and nothing else" '[ -z "$(paw screen --copy --no-window)" ] && [ "$(cat copied)" = "--type image/png" ] && [ "$(size clipboard)" = 1920x1080 -o "$(size clipboard)" = 1280x720 ]'
paw screen --delay 20 --no-window & W=$!; sleep .7
check "a wait is called off" '[ -e "$XDG_RUNTIME_DIR/pawprint/wait.json" ] && paw cancel && wait $W && [ ! -e "$XDG_RUNTIME_DIR/pawprint/wait.json" ]'

# ---- words and codes ----
F=$(fc-match -f '%{file}' "sans")
magick -size 620x130 xc:'#0b1020' -font "$F" -pointsize 13 -fill '#c8d8f0' -annotate +20+30 'Settings of the desktop' -annotate +20+60 'See https://example.org/fox for more.' dark.png
check "light words on a dark ground" '[ "$(paw words dark.png --no-window | grep -v "^$")" = "Settings of the desktop
See https://example.org/fox for more." ]'
magick -size 520x130 xc:'#f4f4f4' -font "$F" -pointsize 14 -fill '#111' -annotate +20+30 'Name' -annotate +220+30 'Size' -annotate +20+60 'picture.png' -annotate +220+60 '14 KB' -annotate +20+90 'film.mp4' -annotate +220+90 '3 MB' table.png
check "a table stays one" 'paw words table.png --no-window | grep -qE "^film.mp4 {5,}3 MB$"'
check "nothing is said to be so" 'paw words area "2300,150 200x90" --no-window 2>&1 | grep -q "no words"'
if command -v qrencode > /dev/null; then
    qrencode -o qr.png -s 4 'https://example.org/paw?x=ü'; magick qr.png -negate qr-dark.png
    check "QR codes, light on dark too" '[ "$(paw codes qr.png --no-window)$(paw codes qr-dark.png --no-window)" = "https://example.org/paw?x=ühttps://example.org/paw?x=ü" ]'
fi

# ---- films ----
state() { paw record state | jq -r ".$1"; }
t=$(now); f=$(paw record area "400,300 401x301" --sound none --no-window)
say "a film begins after $(( $(now) - t )) ms"
check "a film is being made" '[ "$(state recording)" = true ] && [ "$(state file)" = "$f" ]'
check "one at a time" 'paw record screen --no-window 2>&1 | grep -q "already"'
sleep 2.5; a=$(state seconds); g=$(paw record stop --no-window)
say "$(probe "$g" stream=codec_name,width,height,nb_frames) $(seconds "$g") s, with $(jq -c 'map_values(.way)' "$HOME/.cache/pawprint/recorder.json")"
check "MP4 with even sides" '[ "$g" = "$f" ] && [ "$(probe "$g" stream=codec_name,width,height)" = h264,400,300 ] && near "$(seconds "$g")" "$a" .6'
ffmpeg -v error -y -i "$g" -vf fps=5 -f image2 film-%02d.png
check "with what moved in it" '[ "$(magick compare -metric AE film-03.png film-05.png null: 2>&1 | cut -d" " -f1 | cut -d. -f1)" != 0 ] && near "$(pixel film-03.png 200,150 | cut -d, -f2)" 192 3'
check "nothing is left behind" '[ "$(state recording)" = false ] && [ -z "$(ls -d "$HOME"/.cache/pawprint/film-* 2>/dev/null)" ] && [ ! -e "$XDG_RUNTIME_DIR/pawprint/film.json" ]'

paw record screen WAYLAND-1 --sound none --no-window > /dev/null; sleep 1.2
paw record pause > /dev/null; sleep .3; a=$(state seconds); sleep 1.5; b=$(state seconds)
check "it is held" '[ "$(state paused)" = true ] && [ "$a" = "$b" ]'
paw record pause > /dev/null; sleep 1.2; f=$(paw record stop --no-window)
say "with a pause: $(seconds "$f") s, $(probe "$f" stream=nb_frames) pictures"
check "without the pause" 'near "$(seconds "$f")" 2.6 .9 && [ "$(probe "$f" stream=width,height)" = 1920,1080 ]'

kill $Q; sleep .5 # nothing moves any more
paw record screen WAYLAND-1 --sound none --no-window > /dev/null; sleep 2
t=$(now); f=$(paw record stop --no-window); say "a still screen: $(seconds "$f") s, ended after $(( $(now) - t )) ms"
check "a still screen makes a film too" 'near "$(seconds "$f")" 2.2 .9'
qs -p "$ROOT/tests/pawprint" --no-color >> qs.log 2>&1 & Q=$!
for _ in $(seq 100); do [ "$(hyprctl -j clients | jq length)" = 2 ] && break; sleep .1; done; sleep 1
G=$(at Green address); move "$G" 1800 60

paw record all --sound none --no-window > /dev/null; sleep 2; f=$(paw record stop --no-window)
check "all screens in one" '[ "$(probe "$f" stream=width,height)" = 5120,2360 ] && near "$(seconds "$f")" 2.1 .9'
ffmpeg -v error -y -ss 1 -i "$f" -frames:v 1 all-film.png
check "each at its place" 'near "$(pixel all-film.png 4800,600 | cut -d, -f3)" 128 4 && near "$(pixel all-film.png 1000,1600 | cut -d, -f1)" 128 4'
check "dark is as dark as on the screen" 'near "$(pixel all-film.png 1000,240 | cut -d, -f1)" 32 4 && near "$(pixel all-film.png 1000,240 | cut -d, -f3)" 64 4 && near "$(pixel all-film.png 220,240 | cut -d, -f1)" 255 4'

for kind in gif webp webm; do
    echo "{\"pawFilm\": \"$kind\", \"pawFps\": 30}" > "$HOME/.config/furarchy/hypr-shell.json"
    paw record area "1700,0 220x200" --sound none --no-window > /dev/null; sleep 1.5; f=$(paw record stop --no-window)
    say "$kind: $(magick identify "$f[0]" 2>/dev/null | cut -d' ' -f2,3) $(stat -c %s "$f") bytes"
    # The very first picture of a small encoder is a rough one.
    ffmpeg -v error -y -ss .5 -i "$f" -frames:v 1 -update 1 dark.png 2> /dev/null || magick "$f[0]" dark.png
    check "a $kind with its colours" 'near "$(pixel dark.png 50,20 | cut -d, -f1)" 32 6 && near "$(pixel dark.png 50,20 | cut -d, -f3)" 64 6'
    check "a $kind" '[ "${f##*.}" = $kind ] && { [ $kind = webm ] && [ "$(probe "$f" stream=codec_name,width,height)" = vp9,220,200 ] || [ "$(magick identify "$f" | wc -l)" -gt 6 ]; }'
done
rm "$HOME/.config/furarchy/hypr-shell.json"

pactl load-module module-null-sink sink_name=paw_test > /dev/null; pactl set-default-sink paw_test
ffmpeg -nostdin -v error -re -f lavfi -i "sine=frequency=440:duration=60" -f pulse -device paw_test tone & T=$!
sleep .5; paw record area "400,300 200x200" --sound desktop --no-window > /dev/null; sleep 2.5; f=$(paw record stop --no-window)
loud() { ffmpeg -nostdin -i "$1" -af volumedetect -vn -f null - 2>&1 | sed -n 's/.*max_volume: \([-0-9.]*\) dB/\1/p'; }
say "sound: $(probe "$f" stream=codec_name a:0) $(loud "$f") dB"
check "the sound of the desktop" '[ "$(probe "$f" stream=codec_name a:0)" = aac ] && near "$(loud "$f")" -18 7'
check "without a microphone it says so" 'paw record screen --sound microphone --no-window 2>&1 | grep -q "no microphone"'
# A second one that stands in for a microphone.
pactl load-module module-null-sink sink_name=paw_room > /dev/null; pactl load-module module-remap-source master=paw_room.monitor source_name=paw_mic > /dev/null; pactl set-default-source paw_mic; sleep .3
paw record area "400,300 200x200" --sound both --no-window > /dev/null; sleep 2; f=$(paw record stop --no-window)
check "both at once" '[ "$(probe "$f" stream=codec_name a:0)" = aac ] && near "$(loud "$f")" -18 7'
kill $T

# ---- when things break ----
# The last few seconds are still in the recorder's memory then.
rm -f told; f=$(paw record area "1700,200 220x200" --sound none --no-window); sleep 9
pkill -KILL -x wf-recorder # all in here are ours: the test has processes of its own
for _ in $(seq 50); do [ -e "$XDG_RUNTIME_DIR/pawprint/film.json" ] || break; sleep .1; done; sleep .5
say "$(cat told)"
check "a recorder that breaks is said, and what there is is kept" 'grep -q "ended by itself" told && grep -q "crashed" told && near "$(seconds "$f")" 6 5'
paw record area "400,300 200x200" --sound none --no-window > /dev/null; sleep 1.5
kill -KILL "$(jq .keeper "$XDG_RUNTIME_DIR/pawprint/film.json")"; sleep 1
check "without its keeper the recorder ends" '! pidof -q wf-recorder && [ "$(state recording)" = false ]'
before=$(ls "$HOME/Videos" | wc -l)
paw record area "400,300 200x200" --sound none --no-window > /dev/null; sleep .5; paw record stop --no-window > /dev/null
for _ in $(seq 100); do grep -q "cut short" told && break; sleep .1; done
check "and the next film brings back what was cut off" '[ "$(ls "$HOME/Videos" | wc -l)" = $((before + 2)) ] && grep -q "cut short" told'
paw record area "400,300 200x200" --sound none --no-window > /dev/null; sleep .8
kill -TERM "$(jq .keeper "$XDG_RUNTIME_DIR/pawprint/film.json")"
for _ in $(seq 50); do [ -e "$XDG_RUNTIME_DIR/pawprint/film.json" ] || break; sleep .1; done
check "at the end of the session it is made whole" '[ "$(ls "$HOME/Videos" | wc -l)" = $((before + 3)) ]'

kill $Q $H; sleep .5; kill $K
exit $FAIL
