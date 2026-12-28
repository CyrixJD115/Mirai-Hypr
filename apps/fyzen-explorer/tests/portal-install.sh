#!/usr/bin/env bash
# Exercise the installed files without touching the session bus or desktop.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
bin=$(bash "$root/tests/find-binary.sh" "${1:-}")
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/picker test" XDG_RUNTIME_DIR="$tmp/rt"
export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
unset DBUS_SESSION_BUS_ADDRESS WAYLAND_DISPLAY
dir="$XDG_CONFIG_HOME/xdg-desktop-portal"
lua="$XDG_CONFIG_HOME/hypr/hyprland.lua"
mkdir -p "$dir" "$(dirname "$lua")" "$XDG_RUNTIME_DIR"
echo 'hl.env("QT_QPA_PLATFORMTHEME", "kde")' >"$lua"
cp "$lua" "$tmp/original.lua"
cat >"$tmp/preferred" <<'EOF'
[preferred]
default=kde;gtk
org.freedesktop.impl.portal.FileChooser=kde
org.freedesktop.impl.portal.ScreenCast=kde
EOF
cp "$tmp/preferred" "$dir/portals.conf"
"$root/install.sh" --binary "$bin" --hyprland-portal
"$root/portal.sh" install
cmp "$dir/portals.conf" "$tmp/preferred"
grep -Fxq 'org.freedesktop.impl.portal.FileChooser=fyzen' "$dir/hyprland-portals.conf"
grep -Fxq 'org.freedesktop.impl.portal.ScreenCast=kde' "$dir/hyprland-portals.conf"
test "$(grep -c 'fyzen-filechooser/clients.lua' "$lua")" = 1
desktop-file-validate "$XDG_DATA_HOME/applications/org.furarchy.FyzenExplorer.Picker.desktop"
test -f "$XDG_DATA_HOME/dbus-1/services/org.freedesktop.impl.portal.desktop.fyzen.service"
test -f "$XDG_DATA_HOME/xdg-desktop-portal/portals/fyzen.portal"
"$root/portal.sh" remove
cmp "$lua" "$tmp/original.lua"
test ! -e "$dir/hyprland-portals.conf"
test ! -e "$XDG_DATA_HOME/xdg-desktop-portal/portals/fyzen.portal"
cp "$tmp/preferred" "$dir/hyprland-portals.conf"
"$root/portal.sh" install
echo '-- User changes survive removal' >>"$lua"
"$root/portal.sh" remove
grep -q 'User changes survive removal' "$lua"
cmp "$dir/hyprland-portals.conf" "$tmp/preferred"
echo PORTAL_INSTALL_OK
