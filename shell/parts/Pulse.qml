import QtQuick
import qs.core

// Beats while it can be seen: `t` runs on, `beat` is called with the seconds.
Item {
    id: root
    property bool behind: false // windows are in front
    property bool wanted: true
    property real t: 0
    // A still widget must finish its entrance, even if movement was stopped
    // halfway through. Do not restart its entrance when motion resumes.
    property real buildSeconds: 0
    property real built: 1
    function rebuild() { built = buildSeconds > 0 && Motion.allowed ? 0 : 1 }
    signal beat(real seconds)
    readonly property int every: !wanted || !visible ? 0 : !behind ? 1 : ({ full: 1, slow: 8, still: 0 })[Settings.o.motionBehind] ?? 0
    property bool counted: false
    function count() { const now = every > 0; if (now !== counted) { Motion.eyes += now ? 1 : -1; counted = now } }
    onEveryChanged: count()
    Component.onCompleted: { count(); rebuild() }
    Component.onDestruction: if (counted) Motion.eyes--
    Connections {
        target: Motion
        enabled: root.buildSeconds > 0
        function onAllowedChanged() { if (!Motion.allowed) root.built = 1 }
    }
    Connections {
        target: Motion
        enabled: root.every > 0
        function onBeat(turn, seconds) {
            if (turn % root.every) return
            const dt = seconds * root.every
            root.t += dt
            if (root.built < 1) root.built = Math.min(1, root.built + dt / root.buildSeconds)
            root.beat(dt)
        }
    }
}
