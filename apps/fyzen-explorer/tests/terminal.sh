#!/usr/bin/env bash
# Exercise the real Qt item and PTY without touching the desktop, shell startup
# files, user clipboard, or terminal settings.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -m 700 "$tmp"/{home,run}
"$(qmake6 -query QT_HOST_LIBEXECS)/moc" "$root/src/terminal.hpp" -o "$tmp/terminal.hpp.moc"
c++ -std=c++17 -fPIC -Wall -Wextra -I"$tmp" -I"$root/src" \
    "$root/src/terminal.cpp" "$root/tests/terminal.cpp" \
    $(pkg-config --cflags --libs Qt6Quick Qt6Test vterm) -o "$tmp/test"

cd "$tmp/home"
env -i PATH=/usr/bin:/bin LANG=C.UTF-8 TERM=xterm-256color HOME="$tmp/home" \
    XDG_RUNTIME_DIR="$tmp/run" XDG_CONFIG_HOME="$tmp/home/.config" \
    SHELL=/bin/bash PS1='fy> ' HISTFILE=/dev/null \
    QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
    timeout 45 "$tmp/test" "$root/qml/views/TerminalPanel.qml"
