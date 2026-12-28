pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs

// The music of the desktop. `den ambience` loops three layers without a seam;
// here is decided how loud each is. Either the whole piece plays, or the
// second layer comes with work and the third with what you do.
Singleton {
    id: root
    readonly property var o: Settings.o
    readonly property bool on: o.ambience && Ui.awake
    // The digital sets add event sounds only. Keep the underlying loops.
    readonly property string set: o.ambienceSet || (o.soundSet === "pulse" ? "servo" : o.soundSet === "sweep" ? "drone" : o.soundSet)
    readonly property string folder: Sounds.folder(set)
    property var packs: ["drone", "servo"] // those there are
    readonly property string title: set.charAt(0).toUpperCase() + set.slice(1).replace(/-/g, " ")
    property real work: 0   // 0 to 1, slowly follows the processor
    property real you: 0    // rises with windows and workspaces, dies away
    readonly property bool hushed: (Motion.game && o.ambienceGames) || GlobalStates.screenLocked
    readonly property var levels: {
        if (!on || hushed) return [0, 0, 0]
        const v = o.ambienceVolume * 1.5, live = o.ambienceLive
        return [v * o.ambienceLow, v * o.ambienceMid * (live ? 0.35 + 0.65 * work : 1), v * o.ambienceHigh * (live ? 0.25 + 0.75 * you : 1)].map(x => Math.min(1, x))
    }
    readonly property real beside: ({ silent: 0, same: 1 })[o.ambienceOthers] ?? 0.5
    readonly property string line: "mix " + [...levels, beside].map(v => v.toFixed(3)).join(" ")
    onLineChanged: { tell(line); if (Sounds.muted && on) console.info("ambience:", line) }
    function tell(words) { if (player.running) player.write(words + "\n") }
    function toggle() { Settings.o.ambience = !Settings.o.ambience }
    function next(by) { const i = packs.indexOf(set); Settings.o.ambienceSet = packs[(i + by + packs.length) % packs.length] }
    function seek(s) { at = s; tell("seek " + s.toFixed(1)) }

    // For those who show it: where it is, and what is heard of each layer.
    property int watchers: 0
    property real at: 0
    property real length: 0
    property var heard: [0, 0, 0]
    property bool others: false // something else can be heard
    onWatchersChanged: tell("tell " + (watchers > 0))
    Process {
        id: player
        running: root.on && !Sounds.muted
        command: ["den", "ambience", root.folder]
        stdinEnabled: true
        onStarted: { root.tell(root.line); root.tell("tell " + (root.watchers > 0)) }
        onRunningChanged: if (!running) root.heard = [0, 0, 0]
        stdout: SplitParser { onRead: said => { const p = said.split(" "); root.at = +p[0]; root.length = +p[1]; root.heard = [+p[2], +p[3], +p[4]]; root.others = p[5] === "true" } }
    }
    onFolderChanged: if (player.running) { player.running = false; again.start() }
    Timer { id: again; interval: 300; onTriggered: player.running = Qt.binding(() => root.on && !Sounds.muted) }
    Process { running: true; command: ["ls", Sounds.packs]; stdout: StdioCollector { onStreamFinished: root.packs = ["drone", "servo", ...text.split("\n").filter(t => t)] } stderr: StdioCollector {} }
    Timer {
        interval: 2000; repeat: true; running: root.on && root.o.ambienceLive && !root.hushed
        onTriggered: {
            const busy = Math.max(0, Math.min(1, (Sys.cpu - 0.06) / 0.5))
            root.work = Math.round((root.work + (busy - root.work) * 0.35) * 50) / 50
            root.you = root.you < 0.02 ? 0 : Math.round(root.you * 0.93 * 100) / 100
        }
    }
    Connections {
        target: Hyprland
        enabled: root.on && root.o.ambienceLive
        function onRawEvent(event) {
            const much = ({ openwindow: 0.35, closewindow: 0.25, workspacev2: 0.3, activewindowv2: 0.08 })[event.name]
            if (much) root.you = Math.min(1, root.you + much)
        }
    }
    function begin() {}
}
