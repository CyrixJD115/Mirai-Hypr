#!/usr/bin/env bash
# Test Quickshell sound playback on a private PipeWire monitor. No physical audio devices.
set -eu
if [[ ${1:-} != --inside ]]; then
    cd "$(dirname "$0")/.."
    out=$(realpath -m "$1")
    test ! -e "$out"
    mkdir -p "$out/home/.config/furarchy"
    export SH=$(realpath "${SHELL_DIR:-$PWD/shell}")
    exec bwrap --ro-bind / / --dev /dev --tmpfs /tmp --proc /proc --bind "$out" "$out" --tmpfs "/run/user/$UID" \
        --unshare-pid --unshare-net --die-with-parent --setenv OUT "$out" --setenv HOME "$out/home" \
        --setenv XDG_RUNTIME_DIR "/run/user/$UID" dbus-run-session -- "$0" --inside
fi
cd "$OUT"
mkdir -p shell/core
cp "$SH"/core/{Sounds,Settings}.qml shell/core
printf 'pragma Singleton\nimport QtQuick\nQtObject { property bool screenLocked: false }\n' > shell/GlobalStates.qml
printf 'pragma Singleton\nimport QtQuick\nQtObject { property bool game: false }\n' > shell/core/Motion.qml
printf 'pragma Singleton\nimport QtQuick\nQtObject { property bool awake: false }\n' > shell/core/Ui.qml
printf 'pragma Singleton\nimport QtQuick\nQtObject { function begin() {} }\n' > shell/core/Ambience.qml
ln -s "$SH/assets" shell/assets
unset XDG_CACHE_HOME XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME PIPEWIRE_REMOTE PIPEWIRE_RUNTIME_DIR DISPLAY WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE FURARCHY_QUIET
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software PULSE_SERVER="unix:$XDG_RUNTIME_DIR/pulse/native"
echo '{"sounds":true,"soundSet":"pulse","soundVolume":1,"soundVolumePanels":1}' > "$HOME/.config/furarchy/hypr-shell.json"
cat >shell/shell.qml <<'QML'
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
ShellRoot {
    IpcHandler {
        target: "test"
        function pack(name: string, gain: real): void {
            Settings.o.soundSet = name
            Settings.o.soundVolumePanels = gain
        }
        function play(): void {
            for (let i = 0; i < 5; ++i) Sounds.play("panel-open")
        }
    }
}
QML
pipewire >pipewire.log 2>&1 & PW=$!
for i in {1..100}; do [[ -S "$XDG_RUNTIME_DIR/pipewire-0" ]] && break; sleep .1; done
wireplumber -p policy >policy.log 2>&1 & WP=$!
pipewire-pulse >pulse.log 2>&1 & PA=$!
for i in {1..100}; do pactl info >/dev/null 2>&1 && break; sleep .1; done
pactl load-module module-null-sink sink_name=silent
sleep 1
pactl list short sinks
qs -p "$OUT/shell" --no-color >shell.log 2>&1 & Q=$!
for i in {1..150}; do grep -q 'Configuration Loaded' shell.log 2>/dev/null && break; sleep .1; done
call() { qs -p "$OUT/shell" ipc call -- test "$@"; }
capture() {
    call pack "$1" "$2"; sleep .5
    parec -d silent.monitor --format=s16le --rate=48000 --channels=2 --latency-msec=20 >"$1-$2.raw" & R=$!
    sleep .45
    call play; sleep 1.4
    kill "$R"; wait "$R" || true
}
capture pulse 1
capture pulse 0.5
capture pulse 0
capture sweep 1
capture servo 1
capture drone 1
kill "$Q" "$WP" "$PA" "$PW"
python3 -I - <<'PY'
from pathlib import Path
from array import array
import wave

events = set("open close workspace panel-open panel-close menu-open menu-close press on off hover start lock unlock note alarm plug unplug".split())
for pack in ("drone", "servo", "pulse", "sweep"):
    folder = Path("shell/assets/sounds") / pack
    for event in events:
        with wave.open(str(folder / (event + ".wav"))) as sound:
            assert sound.getnchannels() == 2 and sound.getsampwidth() == 2
            samples = array("h", sound.readframes(sound.getnframes()))
            assert len(samples) == 2 * sound.getnframes()
            assert 0 < max(map(abs, samples)) < 20000, (pack, event)
            if pack in ("pulse", "sweep"):
                assert sound.getframerate() == 24000
                assert max(map(abs, samples[:2] + samples[-2:])) < 10, (pack, event)
    print("pass", pack, len(events), "files")

def peak(name):
    samples = array("h", Path(name + ".raw").read_bytes())
    assert len(samples) > 48000, name
    level = max(map(abs, samples))
    print(name, "peak", level)
    return level

full = peak("pulse-1")
assert 8500 < full < 9800
assert abs(peak("pulse-0.5") / full - 0.5) < .03
assert peak("pulse-0") == 0
assert 8500 < peak("sweep-1") < 9800
assert 9300 < peak("servo-1") < 10400
assert 11000 < peak("drone-1") < 12500
print("pass playback, pack changes and panel volume")
PY
