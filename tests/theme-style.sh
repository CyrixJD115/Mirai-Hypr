#!/usr/bin/env bash
# Verify colour and artwork changes independently of the user's Hologram settings.
# Usage from the checkout: tests/theme-style.sh build/theme-style-01
if [[ -z ${INNER:-} ]]; then
    set -euo pipefail
    cd "$(dirname "$0")/.."
    out=$(realpath -m "${1:?pass a new screenshot directory}")
    test ! -e "$out"
    test -x apps/target/release/den
    command -v magick >/dev/null
    # Built, Fyzen's have more in them, for macOS and Windows. Its repository has yet to
    # take the frame that draws the whole scale: until then the one from before is right too.
    for file in holo.frag icon.frag; do
        theirs="apps/fyzen-explorer/assets/shaders/$file"
        case $(sha256sum < "$theirs") in
            d0c939935865ec59*|a19ef938c5e21482*) echo "Fyzen still has $file from before the scale" ;;
            *) cmp "shell/shaders/$file" "$theirs" ;;
        esac
    done
    export HOME="$out/profile"
    mkdir -p "$HOME"/{.config,.cache,.local/state}
    unset XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME XDG_CACHE_HOME AUDIO
    cat >"$out/settings.json" <<'JSON'
{"startup":"none","voice":"off","sounds":false,"ambient":false,"motion":false,
 "hologram":true,"holoGlow":1.3,"holoLine":1.2,"holoFrame":"heavy","holoDots":true,"holoReveal":"scan","holoDuration":450}
JSON
    DESKTOP_JSON="$out/settings.json" PART=run RUN='(set -eu; source "$ROOT/tests/theme-style.sh")' \
        tests/shell.sh "$out"
    grep -q 'All theme controls preserved' "$out/run.log"
    if grep -E 'TypeError:|ReferenceError:|Binding loop|[Ff]ailed to (load|create).*shader|@(parts/(HoloIcon|ThemeTile|ThemeLink)|panels/ThemePicker|core/Theme)\.qml' "$out/shell.log"; then
        exit 1
    fi
    # Only the logo widget occupies this crop. A broken or bypassed shader
    # must not pass just because the wallpaper changes between packs.
    for mode in projected soft; do
        magick "$out/$mode.png" -gravity center -crop 140x140+0+0 +repage "$out/icon-$mode.png"
    done
    if magick compare -metric AE "$out/icon-projected.png" "$out/icon-soft.png" null: 2>"$out/changed"; then
        echo "Hologram did not change the rendered emblem" >&2
        exit 1
    fi
    awk '$1+0 < 100 { exit 1 }' "$out/changed"
    echo "Hologram theme checks passed"
    exit
fi

[[ ${FURARCHY_QUIET:-} == 1 && $HOME == "$OUT/profile" && -S $XDG_RUNTIME_DIR/wl-host ]] || return 2
file="$HOME/.config/furarchy/hypr-shell.json"
hyprctl eval 'hl.config({debug={suppress_errors=true}})'
den packs > "$OUT/builtins.json"
jq -r '.[].name' "$OUT/builtins.json" > "$OUT/ids"
# Import a palette with its own logo and no wallpaper.
cp "$ROOT/themes/furarchy-aurora/logo.png" "$OUT/leaf.png"
jq '.logo = "leaf.png" | .effect = "none"' "$ROOT/themes/example.mirai.json" > "$OUT/leaf.json"
den theme import "$OUT/leaf.json" >> "$OUT/ids"
while read -r id; do
    echo "Checking $id"
    den theme "$id"
    jq -e --arg id "$id" --slurpfile expected "$OUT/settings.json" \
        '(.theme // "mirai") == $id and contains($expected[0])' "$file" >/dev/null
done < "$OUT/ids"
echo "All theme controls preserved"
press furarchy:themes
shot imported
ui ui close
sleep .4
echo '[{"id":"emblem","kind":"fox","screen":"","set":{"ring":false},"x":0.5,"y":0.5,"scale":1,"opacity":1,"turn":0,"tone":"accent","back":"none"}]' > "$HOME/.config/furarchy/widgets.json"
shot projected 1.5
den set desktop:hologram false
shot soft
den theme mirai
jq -e '.hologram == false and .motion == false and .holoFrame == "heavy"' "$file"
press furarchy:themes
shot soft-picker
ui ui close
sleep .4
den set desktop:holoDots false
den set desktop:holoGlow 0
den set desktop:holoFrame fine
den set desktop:hologram true
den theme furarchy
jq -e '.hologram and .holoGlow == 0 and .holoDots == false and .holoFrame == "fine"' "$file"
press furarchy:themes
shot fine
