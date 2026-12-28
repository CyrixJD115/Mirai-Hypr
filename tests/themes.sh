#!/usr/bin/env bash
# Check a new profile in a nested compositor. Requires a release build, wtype and jq.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
out=$(realpath -m "${1:?usage: tests/themes.sh <new output directory>}")
mkdir -p "$out"
[[ ! -e $out/home && ! -e $out/profile ]] || { echo "Use a fresh output directory" >&2; exit 1; }
export HOME="$out/profile"
mkdir -p "$HOME"/{.config,.cache,.local/state}
unset XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME XDG_CACHE_HOME
export DESKTOP_JSON="$out/desktop.json" PART=run
echo '{"motion":false,"voice":"off","sounds":false,"startup":"none"}' > "$DESKTOP_JSON"
# shell.sh supplies ui, press and shot in its private session.
export RUN='(
    set -eu
    file="$HOME/.config/furarchy/hypr-shell.json"
    wait_for() {
        for n in {1..50}; do
            if jq -e "$1" "$file" >/dev/null; then return; fi
            sleep .1
        done
        jq "{theme, wallpaper, themeWallpapers}" "$file" >&2
        return 1
    }
    den packs > "$OUT/packs.json"
    jq -e ".[0].name == \"mirai\" and .[1].title == \"Furarchy\" and all(.[]; .wallpaper != \"\")" "$OUT/packs.json"
    press furarchy:themes
    shot themes
    wtype -k Tab -s 150 -k Right -s 150 -k Return
    wait_for ".theme == \"mirai\" and (.wallpaper | endswith(\"02-signal.webp\"))"
    shot signal
    ui ui close
    den theme furarchy
    wait_for ".theme == \"furarchy-vortex\" and .wallpaper == \"\""
    den theme furarchy "$(jq -r ".[1].wallpapers[2]" "$OUT/packs.json")"
    wait_for ".wallpaper | endswith(\"03-quiet.webp\")"
    den theme mirai
    wait_for ".wallpaper | endswith(\"02-signal.webp\")"
    den theme vortex
    wait_for ".wallpaper | endswith(\"03-quiet.webp\")"
    den wall own
    wait_for ".wallpaper == \"\""
    hyprctl eval "hl.monitor({output = \"\", mode = \"1920x1080@60\", position = \"0x0\", scale = 2.0})"
    sleep .6
    hyprctl -j monitors | jq -e ".[0].scale == 2"
    press furarchy:themes
    shot compact
    ui ui close
    den theme template > "$OUT/example.mirai.json"
    den theme check "$OUT/example.mirai.json"
    test "$(den theme import "$OUT/example.mirai.json")" = jade-rain
    test "$(den theme import "$OUT/example.mirai.json")" = jade-rain-2
    for name in mirai furarchy aurora ember midnight navy synth twilight; do
        den theme export "$name" "$OUT/$name"
        manifest="$OUT/$name/theme.mirai.json"
        den theme check "$manifest"
        test "$(den theme import "$manifest")" = "$name-2"
    done
    # Imports create independent copies and leave the active theme untouched.
    wait_for ".theme == \"furarchy-vortex\" and .wallpaper == \"\""
    den packs > "$OUT/imported.json"
    jq -e "[.[] | select(.mine and .logo != \"\" and (.wallpapers | length) == 3)] | length == 8" "$OUT/imported.json"
    den theme jade-rain
    wait_for ".theme == \"jade-rain\" and .wallpaper == \"\""
    shot palette-only
)'
"$root/tests/shell.sh" "$out"
if grep -E '(ThemePicker|core/Theme|core/Settings)\.qml.*(Error|failed|invalid|Cannot|Unable)' "$out/shell.log"; then
    exit 1
fi
