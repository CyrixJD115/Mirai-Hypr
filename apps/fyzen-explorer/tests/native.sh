#!/usr/bin/env bash
# Check the installed-theme search path and icon cache with distinctive local
# fixtures. No host settings, display server or shell startup files are used.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
bin=$(bash "$here/find-binary.sh" "${1:-}")
tmp=$(mktemp -d)
trap 'rm -r -- "$tmp"' EXIT
cd "$tmp"
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data"
export XDG_CACHE_HOME="$tmp/cache" XDG_STATE_HOME="$tmp/state" XDG_RUNTIME_DIR="$tmp/rt"
export SHELL=/bin/bash HISTFILE=/dev/null PS1='test> ' FYZEN_TRASH=home FYZEN_DEVICES="$tmp/devices.json"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1
unset WAYLAND_DISPLAY DISPLAY DBUS_SESSION_BUS_ADDRESS HYPRLAND_INSTANCE_SIGNATURE
mkdir -m700 "$XDG_RUNTIME_DIR"
echo '[]' >"$FYZEN_DEVICES"
base="$HOME/native-fixture"
mkdir -p "$base/folder" "$XDG_CONFIG_HOME/gtk-3.0"
touch "$base/Note.MD"
printf '[Settings]\ngtk-icon-theme-name=TestPack\n' >"$XDG_CONFIG_HOME/gtk-3.0/settings.ini"
make_theme() {
    mkdir -p "$1/scalable"
    printf '[Icon Theme]\nName=%s\nDirectories=scalable\n\n[scalable]\nType=Scalable\nSize=48\nMinSize=8\nMaxSize=256\n' "${1##*/}" >"$1/index.theme"
    printf '<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48"><rect width="48" height="48" fill="%s"/></svg>' "$2" >"$1/scalable/folder.svg"
    cp "$1/scalable/folder.svg" "$1/scalable/folder-music.svg"
}
make_theme "$XDG_DATA_HOME/icons/TestPack" '#cb13ff'
make_theme "$HOME/Local Pack" '#ff8631'
mkdir -p "$XDG_DATA_HOME/icons/CursorOnly"
printf '[Icon Theme]\nName=CursorOnly\n' > "$XDG_DATA_HOME/icons/CursorOnly/index.theme"
for step in SAVED RESTORED; do
    timeout 10 "$bin" --no-dbus --view grid --width 1200 --height 820 --wait 3200 \
        --capture "$step.png" --script "$here/native.js" "$base" 2>&1 | tee log
    grep -q "NATIVE_$step" log
    if grep -Eq 'qrc:|Error:|FAILED|panicked' log; then exit 1; fi
done
python3 - <<'PY'
from PIL import Image
for name in ("SAVED", "RESTORED"):
    image = Image.open(name + ".png").convert("RGB")
    # The file grid must render the imported pack after a live switch and
    # again after restart. Also catch software Shape drawing past the clip.
    colors = image.crop((230, 135, 860, 260)).getcolors(1 << 20)
    assert any(rgb == (255, 134, 49) and count > 200 for count, rgb in colors), name
    assert len(image.crop((900, 375, 1160, 705)).getcolors(1 << 20)) < 5, name
print("Native icon pixels, theme reload and terminal clipping verified")
PY
