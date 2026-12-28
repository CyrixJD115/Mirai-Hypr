#!/usr/bin/env bash
# Repeatable large-folder test. Report timings, assert behavior independently
# of machine speed. The application only touches the generated fixture.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
bin=$(bash "$here/find-binary.sh" "${1:-}")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data"
export XDG_CACHE_HOME="$tmp/cache" XDG_RUNTIME_DIR="$tmp/rt" XDG_STATE_HOME="$tmp/state"
export FYZEN_TRASH=home FYZEN_DEVICES="$tmp/devices.json"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1
unset WAYLAND_DISPLAY DISPLAY DBUS_SESSION_BUS_ADDRESS
mkdir -m700 "$XDG_RUNTIME_DIR"
echo '[]' >"$FYZEN_DEVICES"
base="$HOME/fyzen-explorer-stress"
mkdir -p "$base"/folder{01..24}
extensions=(txt rs html md csv zip toml sh)
for ((i=0; i<5120; ++i)); do
    printf -v file 'item%05d.%s' "$i" "${extensions[i % 8]}"
    printf 'record %d\n' "$i" >"$base/$file"
done
timeout 35 "$bin" --no-dbus --view list --script "$here/stress.js" "$base" 2>&1 | tee "$tmp/log"
grep -q 'STRESS_OK' "$tmp/log"
if grep -Eq 'qrc:|STRESS_FAILED|Error:|roteiro:|panicked' "$tmp/log"; then exit 1; fi
