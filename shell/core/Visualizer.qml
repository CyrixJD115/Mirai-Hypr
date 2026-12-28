pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// The island and media controls read different Cava formats. Recreate the
// process only after the user finishes adjusting the cap. Changes in load
// are handled on the stream, to avoid reconnecting to PipeWire every second.
Scope {
    id: root
    required property bool wanted
    required property string config
    property var points: []
    readonly property int cap: Math.max(1, Math.min(60, Settings.o.barsFps, Settings.o.fpsLimit, Motion.refresh))
    readonly property real fps: Motion.rate("Bars", cap)
    readonly property bool active: wanted && Settings.o.motion && !Motion.paused && fps > 0 && !GlobalStates.screenLocked
    onCapChanged: settle.restart()
    onActiveChanged: if (!active) points = []
    Timer { id: settle; interval: 180 }
    Loader {
        active: root.active && !settle.running
        sourceComponent: Process {
            id: cava
            running: true
            readonly property real period: 1000 / Math.max(1, root.fps)
            property double next: 0
            onPeriodChanged: next = 0
            command: ["bash", "-c", 'exec cava -p <(sed "s/^framerate.*/framerate = $1/" "$0")', root.config, String(root.cap)]
            stdout: SplitParser {
                onRead: line => {
                    if (!root.active) return
                    const now = Date.now()
                    if (now + 500 / root.cap < cava.next && cava.next - now < 2000) return
                    const due = cava.next + cava.period
                    cava.next = due > now && due < now + 2000 ? due : now + cava.period
                    root.points = line.trim().split(";").filter(n => n.length > 0).map(Number)
                }
            }
            onExited: root.points = []
        }
    }
}
