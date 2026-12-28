#!/usr/bin/env bash
# Exercise the embedded QML and Rust together, including clipboard and async jobs.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
bin=$(bash "$here/find-binary.sh" "${1:-}")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$bin" "$tmp/fyzen-explorer"
cd "$tmp"
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data" XDG_CACHE_HOME="$tmp/cache" XDG_RUNTIME_DIR="$tmp/rt"
mkdir -m700 "$XDG_RUNTIME_DIR"
export FYZEN_TRASH=home FYZEN_DEVICES="$tmp/devices.json"
echo '[]' >"$tmp/devices.json"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1
unset WAYLAND_DISPLAY DISPLAY DBUS_SESSION_BUS_ADDRESS
base="$HOME/fyzen-explorer-test-fixture"
mkdir -p "$base"/{dest,second}
echo "amber" >"$base/data #1.txt"
echo "blue" >"$base/sample.txt"
timeout 20 ./fyzen-explorer --view list --script "$here/workflow.js" "$base" 2>&1 | tee log
grep -q 'WORKFLOW_OK' log
! grep -Eq 'qrc:|WORKFLOW_FAILED|Error:|roteiro:|panicked' log || exit 1
test -f "$base/second/data #1.txt"
test -L "$base/dest/data #1.txt"
test -f "$base/more.md"
test -d "$base/fresh"
test ! -e "$base/sample.txt"
grep -qx amber "$base/renamed.txt"
grep -q '"zoom": 120' "$XDG_CONFIG_HOME/furarchy/fyzen-explorer/preferences.json"
grep -q '"rememberPerFolder": true' "$XDG_CONFIG_HOME/furarchy/fyzen-explorer/preferences.json"
grep -q '"newTab": "Ctrl+Alt+T"' "$XDG_CONFIG_HOME/furarchy/fyzen-explorer/preferences.json"
cat > restore.js <<'JS'
const t = arquivos.aba
if (t.visao !== "grade" || t.ordem !== "tamanho" || !t.mostrarOcultos ||
        !arquivos.lembrarVisaoPorPasta || arquivos.zoom !== 120 || arquivos.atalhos.novaAba !== "Ctrl+Alt+T")
    throw Error("Preferences did not survive a restart")
console.log("RESTORE_OK")
janela.close()
JS
timeout 8 ./fyzen-explorer --script restore.js "$base" 2>&1 | tee restore.log
grep -q 'RESTORE_OK' restore.log
if grep -Eq 'qrc:|Error:|panicked' restore.log; then exit 1; fi
echo 'Verified resulting files and restored preferences after restart'
