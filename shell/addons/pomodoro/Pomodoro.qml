pragma Singleton
import QtQuick
import Quickshell
import qs.core

// One timer for all screens.
Singleton {
    id: root
    property int work: 25
    property int rest: 5
    property bool on: false
    property bool resting: false
    property double until: 0
    property int left: 0
    readonly property int whole: (resting ? rest : work) * 60
    readonly property real part: on ? 1 - left / whole : 0
    readonly property string words: Math.floor(left / 60) + ":" + String(left % 60).padStart(2, "0")
    function begin(r) { resting = r; until = Date.now() + (r ? rest : work) * 60000; left = whole; on = true }
    function toggle() { if (on) { on = false; Live.task("pomodoro", "", 0) } else begin(false) }
    Timer {
        interval: 1000; repeat: true; running: root.on; triggeredOnStart: true
        onTriggered: {
            root.left = Math.max(0, Math.round((root.until - Date.now()) / 1000))
            Live.task("pomodoro", root.resting ? "Rest" : "Focus", Math.round(root.part * 100))
            if (root.left > 0) return
            const next = !root.resting
            Quickshell.execDetached(["notify-send", "-a", "Focus timer", next ? "Time to stretch" : "Back to it", (next ? root.rest : root.work) + " minutes"])
            root.begin(next)
        }
    }
}
