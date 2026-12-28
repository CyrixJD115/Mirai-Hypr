#!/usr/bin/env bash
# Exercise live Den theme changes in one running copy of the packaged app.
# Usage: tests/theme.sh [path-to-fyzen-explorer]
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
binary=$(bash "$here/find-binary.sh" "${1:-}")
tmp=$(mktemp -d)
pid=
cleanup() {
    if [[ -n $pid ]]; then
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    fi
    if [[ -f $tmp/log ]]; then cat "$tmp/log"; fi
    rm -rf -- "$tmp"
}
trap cleanup EXIT
cp "$binary" "$tmp/fyzen-explorer"
cd "$tmp"

export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data"
export XDG_RUNTIME_DIR="$tmp/rt" XDG_CACHE_HOME="$tmp/cache" XDG_STATE_HOME="$tmp/state"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1
export FYZEN_TRASH=home FYZEN_DEVICES="$tmp/devices.json"
unset DBUS_SESSION_BUS_ADDRESS DISPLAY WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE
mkdir -m700 "$XDG_RUNTIME_DIR"
echo '[]' >devices.json

den=$XDG_CONFIG_HOME/furarchy
config=$den/hypr-shell.json
a=$den/themes/fyzen-explorer-test-a
b=$den/themes/fyzen-explorer-test-b
tuner=$XDG_RUNTIME_DIR/furarchy/tuner.json
base=$HOME/theme-test
mkdir -p "$a" "$b" "$base/other" "$XDG_RUNTIME_DIR/furarchy"
printf 'Keep me selected\n' >"$base/selection.txt"
printf 'Other tab\n' >"$base/other/file.txt"

# Match Den's write-to-temp-then-rename behavior. A later in-place edit of the
# same file only reaches Qt if its watch was restored after the rename.
atomic() {
    printf '%s\n' "$2" >"$1.next"
    mv -f -- "$1.next" "$1"
}
colors() {
    printf 'accent = "%s"\nbackground = "%s"\nblue = "#8DC8FF"\nred = "#EA6458"\n' "$1" "$2"
}
colors '#E3B147' '#0A1023' >"$a/colors.toml"
colors '#50FAC3' '#381634' >"$b/colors.toml"
echo '{"title":"First light"}' >"$a/theme.json"
echo '{"title":"Deep water"}' >"$b/theme.json"
active='{"theme":"fyzen-explorer-test-a","appFps":90,"fpsLimit":65,"holoFrame":"heavy","holoReveal":"sweep","holoDuration":600,"motionSpeed":1.5,"holoLine":2,"holoGlow":1.5}'
quiet='{"theme":"fyzen-explorer-test-b","motion":false,"hologram":false,"holoDots":false,"holoLine":0.5}'
echo "$active" >"$config"
echo '{"levels":{"Apps":100},"app_fps":120}' >"$tuner"

cat > test.js <<'JS'
const a = arquivos, w = janela, tab = a.aba
const root = tab.caminho, path = root + "/selection.txt", original = w.color.toString()
let step = 0, since = Date.now()
function check(ok, reason) { if (!ok) throw Error(reason) }
function initialize() {
    check(root.endsWith("/theme-test"), "Unexpected test directory")
    const i = tab.indiceDe(path)
    check(i >= 0, "Missing fixture")
    tab.selecionar(i, "unico")
    a.novaAba(root + "/other")
    a.abaAtual = 0
}
function intact() {
    check(a.abas.length === 2 && a.aba === tab && a.abaAtual === 0, "Tab identity changed")
    check(a.abas[1].caminho === root + "/other" && tab.caminho === root, "Path changed")
    check(tab.visao === "lista" && tab.podeVoltar, "View or history changed")
    check(tab.selecionados.length === 1 && tab.selecionados[0] === path, "Lost selection")
}
const checks = [
    ["initial", (p,f) => p.destaque === "#E3B147" && p.nome === "FIRST LIGHT"
        && p.fundo === "#0A1023" && p.secundaria === "#8DC8FF" && p.alerta === "#EA6458"
        && f.on && f.heavy && f.grid && f.fps === 65 && f.line === 2 && f.glow === 1.5
        && f.style === "sweep" && f.speed === 1.5 && f.duration === 400 && !a.reduzir],
    ["switch", (p,f) => p.nome === "DEEP WATER" && p.destaque === "#50FAC3"
        && p.fundo === "#381634" && w.color.toString() !== original && !f.on && !f.heavy
        && !f.grid && f.line === 0.5 && f.duration === 0 && a.reduzir],
    ["colors", (p,f) => p.destaque === "#AABBCC" && p.den.accent === p.destaque && !f.on],
    ["atomicColors", p => p.destaque === "#CCBB44"],
    ["rearmedColors", p => p.destaque === "#74DDF2"],
    ["title", p => p.nome === "NEW TITLE"],
    ["motion", (p,f) => f.on && !a.reduzir && f.duration === 320 && f.fps === 75 && f.grid],
    ["lowTuner", (p,f) => f.fps === 24 && !f.grid && f.glow === 0.6 && !a.reduzir],
    ["paused", (p,f) => f.fps === 0 && f.duration === 0 && a.reduzir],
    ["bypass", (p,f) => f.fps === 75 && f.grid && !a.reduzir && f.duration === 320],
    ["return", (p,f) => p.nome === "FIRST LIGHT" && p.destaque === "#E3B147" && f.heavy && f.duration === 400],
    ["rearmedConfig", (p,f) => f.line === 1.25 && f.fps === 55 && !a.reduzir],
]
function observe() {
    try {
        if (a.panes().some(t => t.carregando)) { w.depois(40, observe); return }
        if (a.abas.length === 1 && step === 0) {
            initialize()
            w.depois(80, observe)
            return
        }
        intact()
        const [label, ready] = checks[step]
        const p = a.paleta
        if (ready(p, p.frame)) {
            console.log("THEME_STEP_" + label)
            since = Date.now()
            if (++step === checks.length) {
                console.log("THEME_OK", step)
                w.close()
                return
            }
        } else if (Date.now() - since > 4000) {
            throw Error("Missed " + label + " " + JSON.stringify(a.theme))
        }
        w.depois(40, observe)
    } catch (error) {
        console.error("THEME_FAILED", error.message)
        w.close()
    }
}
observe()
JS

# Synchronize each write with the QML assertion from the previous step. No
# calls to a manual refresh function and no restart between theme updates.
timeout 30 ./fyzen-explorer --no-dbus --script test.js --view list "$base" >log 2>&1 &
pid=$!
observed() {
    for _ in {1..150}; do
        if grep -Fq "THEME_STEP_$1" log; then return 0; fi
        if ! kill -0 "$pid" 2>/dev/null; then break; fi
        sleep .05
    done
    echo "No confirmation from QML for $1" >&2
    return 1
}
observed initial
atomic "$config" "$quiet"
observed switch
colors '#AABBCC' '#381634' >"$b/colors.toml"
observed colors
atomic "$b/colors.toml" "$(colors '#CCBB44' '#381634')"
observed atomicColors
colors '#74DDF2' '#381634' >"$b/colors.toml"
observed rearmedColors
atomic "$b/theme.json" '{"title":"New title"}'
observed title
echo '{"theme":"fyzen-explorer-test-b","holoDuration":640,"motionSpeed":2,"appFps":75}' >"$config"
observed motion
atomic "$tuner" '{"levels":{"Apps":20},"app_fps":24}'
observed lowTuner
echo '{"levels":{"Apps":0},"app_fps":0}' >"$tuner"
observed paused
atomic "$config" '{"theme":"fyzen-explorer-test-b","tunerApps":"never","appFps":75,"holoDuration":640,"motionSpeed":2}'
observed bypass
echo '{"levels":{"Apps":100},"app_fps":120}' >"$tuner"
atomic "$config" "$active"
observed return
# Even a replacement with identical JSON retires the old file's watch.
atomic "$config" "$active"
sleep .4
echo '{"theme":"fyzen-explorer-test-a","appFps":55,"holoLine":1.25}' >"$config"
observed rearmedConfig
wait "$pid"
pid=
grep -Fq 'THEME_OK 12' log
if grep -Eq 'qrc:|THEME_FAILED|Error:|roteiro:|panicked' log; then exit 1; fi
