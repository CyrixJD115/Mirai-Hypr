import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import Quickshell.Io

Base {
    id: root
    property var told: ({}) // { now: { name, since }, days: { "2026-01-31": { name: seconds } } }
    readonly property var week: { Clock.minute; const out = []; for (let i = 6; i >= 0; --i) { const d = new Date(); d.setDate(d.getDate() - i); const of = told.days?.[Qt.formatDate(d, "yyyy-MM-dd")] ?? {}; out.push({ letter: Qt.formatDate(d, "ddd")[0], games: of, all: Object.values(of).reduce((a, b) => a + b, 0) }) } return out }
    readonly property real most: Math.max(3600, ...week.map(d => d.all))
    readonly property var games: { const t = {}; for (const d of week) for (const g in d.games) t[g] = (t[g] ?? 0) + d.games[g]; return Object.entries(t).sort((a, b) => b[1] - a[1]).slice(0, opt("count")) }
    readonly property var since: told.now?.since ?? 0
    property real tick: Date.now()
    function long(s) { return s >= 3600 ? Math.floor(s / 3600) + "h " + Math.floor(s / 60 % 60) + "m" : Math.floor(s / 60) + "m" }
    Timer { interval: 1000; repeat: true; running: root.seen && root.since > 0; triggeredOnStart: true; onTriggered: root.tick = Date.now() }
    Timer { interval: 20000; repeat: true; running: root.seen && !root.told.days; onTriggered: file.reload() } // not there before the first game
    FileView { id: file; path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/furarchy/playtime.json"; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: try { root.told = JSON.parse(text()) } catch (e) {} }
    implicitWidth: opt("width"); implicitHeight: col.height
    Column {
        id: col
        width: parent.width
        spacing: 8
        Title { width: parent.width; text: root.since ? root.told.now.name : "Play time"; tone: root.tone; side: root.since ? Live.span(Math.max(0, root.tick / 1000 - root.since)) : "no game" }
        Row {
            spacing: 6
            Repeater {
                model: root.week
                Item {
                    required property var modelData
                    required property int index
                    width: (col.width - 36) / 7; height: 58
                    Rectangle { anchors { bottom: parent.bottom; bottomMargin: 14 } width: parent.width; height: 1; color: Qt.alpha(root.tone, 0.2) }
                    Rectangle { anchors { bottom: parent.bottom; bottomMargin: 14 } width: parent.width; height: 44 * parent.modelData.all / root.most; color: Qt.alpha(parent.index === 6 ? Theme.amber : root.tone, 0.55) }
                    Label { anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter } text: parent.modelData.letter; font.pixelSize: 9; track: 0 }
                }
            }
        }
        Label { text: "Today " + root.long(root.week[6].all) + "   ·   this week " + root.long(root.week.reduce((a, d) => a + d.all, 0)); track: 0; color: Theme.fg }
        Repeater { model: root.games; Item { required property var modelData; width: col.width; height: 18; Label { width: parent.width - 70; text: parent.modelData[0]; track: 0 } Label { anchors.right: parent.right; text: root.long(parent.modelData[1]); track: 0 } } }
    }
}
