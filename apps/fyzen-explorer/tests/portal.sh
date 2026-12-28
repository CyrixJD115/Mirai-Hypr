#!/usr/bin/env bash
# Usage: tests/portal.sh [path-to-fyzen-explorer] <empty-output-directory>
# A private session, real xdg-desktop-portal and two nested Wayland compositors.
set -euo pipefail

if [[ $0 != /tmp/portal.sh || ${HOME:-} != /home/tester || ${FYZEN_PORTAL_TEST:-} != 1 ]]; then
    [[ $# == 1 || $# == 2 ]] || { echo "Usage: $0 [binary] <output-directory>" >&2; exit 2; }
    here=$(cd "$(dirname "$0")" && pwd)
    if [[ $# == 2 ]]; then bin=$(bash "$here/find-binary.sh" "$1"); shift
    else bin=$(bash "$here/find-binary.sh"); fi
    out=$(realpath -m "$1")
    mkdir -p "$out"
    [[ -z $(ls -A "$out") ]] || { echo "Output directory must be empty" >&2; exit 1; }
    for cmd in bwrap kwin_wayland Hyprland hyprctl gdbus dbus-run-session grim wl-copy python; do
        command -v "$cmd" >/dev/null || { echo "Missing $cmd" >&2; exit 1; }
    done
    [[ -x /usr/lib/xdg-desktop-portal ]] || { echo "Install xdg-desktop-portal" >&2; exit 1; }
    python -B -c 'from gi.repository import Gio, GLib'
    gpu=()
    for node in /dev/dri/renderD*; do
        [[ ! -c $node ]] || gpu+=(--dev-bind "$node" "$node")
    done
    # No host display, session bus, home, input devices, network or portal config.
    # Only the empty output directory is writable outside the namespace.
    exec timeout --kill-after=3 95 bwrap --ro-bind / / --dev /dev "${gpu[@]}" \
        --unshare-all --proc /proc --die-with-parent --tmpfs /tmp --tmpfs /home --tmpfs /run \
        --ro-bind-try /run/udev /run/udev --dir /home/tester --dir "/run/user/$UID" \
        --bind "$out" /tmp/result --ro-bind "$bin" /tmp/fyzen-explorer \
        --ro-bind "$here/test.lua" /tmp/test.lua --ro-bind "$here/portal.py" /tmp/portal.py \
        --ro-bind "$here/portal.sh" /tmp/portal.sh --chdir /tmp --clearenv \
        --setenv PATH /usr/bin:/bin --setenv HOME /home/tester --setenv FYZEN_PORTAL_TEST 1 \
        --setenv USER "$(id -un)" --setenv LANG C.UTF-8 --setenv XDG_RUNTIME_DIR "/run/user/$UID" \
        --setenv XDG_DESKTOP_PORTAL_DIR /tmp/portals --setenv XDG_CONFIG_HOME /home/tester/.config \
        --setenv XDG_CURRENT_DESKTOP Hyprland \
        dbus-run-session -- bash /tmp/portal.sh 2>"$out/session.log"
fi

out=/tmp/result
chmod 700 "$XDG_RUNTIME_DIR"
declare -a pids=()
cleanup() {
    for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || true; done
}
trap cleanup EXIT
trap 'echo "Portal test failed at line $LINENO" >&2' ERR
export FYZEN_TRASH=home FYZEN_DEVICES=/tmp/devices.json
echo '[]' >"$FYZEN_DEVICES"
mkdir -p "$XDG_DESKTOP_PORTAL_DIR" "$HOME/.local/share/applications"
cat >"$HOME/.local/share/applications/org.furarchy.FyzenExplorer.Picker.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Fyzen file picker
Exec=/tmp/fyzen-explorer --portal
NoDisplay=true
EOF
cat >"$XDG_DESKTOP_PORTAL_DIR/fyzen.portal" <<'EOF'
[portal]
DBusName=org.freedesktop.impl.portal.desktop.fyzen
Interfaces=org.freedesktop.impl.portal.FileChooser;
EOF
# With XDG_DESKTOP_PORTAL_DIR set, the broker looks here for preferences too.
cat >"$XDG_DESKTOP_PORTAL_DIR/hyprland-portals.conf" <<'EOF'
[preferred]
default=none
org.freedesktop.impl.portal.FileChooser=fyzen
EOF

kwin_wayland --virtual --width 1920 --height 1080 --no-lockscreen --no-global-shortcuts \
    --socket wl-host >"$out/kwin.log" 2>&1 &
kwin=$!
pids+=("$kwin")
for _ in {1..150}; do
    [[ -S $XDG_RUNTIME_DIR/wl-host ]] && break
    kill -0 "$kwin"
    sleep .1
done
test -S "$XDG_RUNTIME_DIR/wl-host"
WAYLAND_DISPLAY=wl-host Hyprland --config /tmp/test.lua >"$out/hypr.log" 2>&1 &
hypr=$!
pids=("$hypr" "$kwin")
for _ in {1..150}; do
    kill -0 "$hypr"
    for sig in "$XDG_RUNTIME_DIR"/hypr/*; do
        [[ -d $sig ]] || continue
        export HYPRLAND_INSTANCE_SIGNATURE=${sig##*/}
    done
    for socket in "$XDG_RUNTIME_DIR"/wayland-*; do
        [[ -S $socket ]] || continue
        export WAYLAND_DISPLAY=${socket##*/}
    done
    if [[ -n ${WAYLAND_DISPLAY:-} && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] &&
        hyprctl version >"$out/version.log" 2>&1; then break; fi
    sleep .1
done
test -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY"
hyprctl dismissnotify -1 >/dev/null
export QT_QPA_PLATFORM=wayland QT_FORCE_STDERR_LOGGING=1 SHELL=/bin/bash HISTFILE=/dev/null
# Bring up the broker first so Qt's app ID registration does not implicitly
# activate a second copy partway through startup.
/usr/lib/xdg-desktop-portal --replace --verbose >"$out/portal.log" 2>&1 &
frontend=$!
pids=("$frontend" "$hypr" "$kwin")
gdbus wait --session --timeout 15 org.freedesktop.portal.Desktop
/tmp/fyzen-explorer --portal >"$out/backend.log" 2>&1 &
backend=$!
pids=("$backend" "$frontend" "$hypr" "$kwin")
gdbus wait --session --timeout 10 org.freedesktop.impl.portal.desktop.fyzen
python -Bu /tmp/portal.py "$frontend" "$backend" | tee "$out/requests.log"
kill -0 "$frontend" "$backend"
if grep -E 'qrc:|TypeError|ReferenceError|panicked|failed to load component|Cannot marshal' "$out/backend.log"; then exit 1; fi
grep -q 'PORTAL_OK' "$out/requests.log"
