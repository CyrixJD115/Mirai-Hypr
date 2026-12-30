import QtQuick

// The one clock of what lives on a page. It draws no more often than the
// desktop lets programs, gets going and comes to rest gently, and then stops:
// a page at rest costs nothing.
Item {
    id: root
    property bool wanted: false
    /// Seconds: of the backdrop, which goes faster and slower with the desktop's motion, and real ones.
    property real scene: 40
    property real now: 0
    property real pace: wanted ? 1 : 0
    Behavior on pace { enabled: Look.motion; NumberAnimation { duration: Look.slow * 2 } }
    readonly property bool running: Look.motion && (wanted || pace > 0)
    property real last: 0
    function step(s) {
        s = Math.min(s, 0.1);
        now += s; scene += s * pace * Look.speed;
    }
    FrameAnimation { running: root.running && (Look.o.every ?? true); onTriggered: root.step(frameTime) }
    Timer {
        running: root.running && !(Look.o.every ?? true)
        repeat: true; interval: Math.max(1, Math.round(1000 / Math.max(1, Look.o.fps ?? 60)))
        onRunningChanged: root.last = Date.now()
        onTriggered: { const t = Date.now(); root.step((t - root.last) / 1000); root.last = t }
    }
}
