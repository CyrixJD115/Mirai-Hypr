pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.services as II

// What is going on right now, for the island: sound, recordings, charging.
Singleton {
    id: root
    readonly property var cfg: Config.options.island
    readonly property var player: II.MprisController.activePlayer
    readonly property bool playing: II.MprisController.isPlaying
    // A pause keeps the song for a while.
    property bool lately: false
    onPlayingChanged: { if (playing) { lately = true; forget.stop() } else forget.restart() }
    Component.onCompleted: lately = playing
    Timer { id: forget; interval: 20000; onTriggered: root.lately = false }
    readonly property bool hasSong: cfg.enable && cfg.media && lately && !!player

    readonly property var bars: visualizer.points
    property int listeners: 0 // widgets that show the sound
    Visualizer {
        id: visualizer
        config: Quickshell.shellPath("assets/cava.conf")
        wanted: root.playing && (root.listeners > 0 || (root.hasSong && root.cfg.visualizer))
    }

    // Dictation: voxtype writes what it is doing into this file.
    readonly property bool listening: cfg.enable && cfg.activities && voice.said === "recording"
    readonly property bool writing: cfg.enable && cfg.activities && voice.said === "transcribing"
    FileView {
        id: voice
        readonly property string said: loaded ? text().trim() : ""
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/voxtype/state"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoadFailed: again.start()
    }
    Timer { id: again; interval: 10000; onTriggered: voice.reload() }

    property double recordingSince: 0
    property int recordingFor: 0
    Process {
        id: look
        command: ["pidof", "-q", "wf-recorder"]
        onExited: code => { if (code !== 0) root.recordingSince = 0; else if (!root.recordingSince) root.recordingSince = Date.now() }
    }
    Timer {
        interval: root.recordingSince ? 1000 : 2500; repeat: true; triggeredOnStart: true
        running: root.cfg.enable && root.cfg.activities
        onTriggered: { look.running = true; root.recordingFor = root.recordingSince ? (Date.now() - root.recordingSince) / 1000 : 0 }
    }
    function stopRecording() { Quickshell.execDetached(["pkill", "-INT", "-x", "wf-recorder"]) }

    // For a few seconds after the plug goes in or out.
    property bool power: false
    property bool settled: false
    Timer { interval: 4000; running: true; onTriggered: root.settled = true }
    Timer { id: calm; interval: 3500; onTriggered: root.power = false }
    Connections { target: II.Battery; function onIsPluggedInChanged() { if (root.settled && root.cfg.activities && II.Battery.available) { root.power = true; calm.restart() } } }

    // Things other programs are doing: `den live ID TITLE [PERCENT]`.
    property var tasks: []
    function task(id, title, at) {
        const others = tasks.filter(t => t.id !== id)
        tasks = title ? [...others, { id, title, at, since: Date.now() }].slice(-4) : others
    }
    // One that is never finished goes after a while without news.
    Timer { interval: 30000; repeat: true; running: root.tasks.length > 0; onTriggered: root.tasks = root.tasks.filter(t => Date.now() - t.since < 900000) }
    readonly property var note: cfg.notifications ? II.Notifications.popupList[II.Notifications.popupList.length - 1] ?? null : null

    function span(s) { const p = n => String(Math.floor(n)).padStart(2, "0"); return (s >= 3600 ? Math.floor(s / 3600) + ":" : "") + p(s / 60 % 60) + ":" + p(s % 60) }
}
