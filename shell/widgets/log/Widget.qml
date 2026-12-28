import QtQuick
import Quickshell.Io
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    readonly property string what: opt("what")
    reads: what !== "journal"
    readonly property int size: opt("size")
    implicitWidth: opt("width"); implicitHeight: (opt("lines") + 1) * (size + 6) + 8
    property var said: []
    Process {
        running: root.what === "journal" && root.seen
        command: ["journalctl", "-f", "-n", "30", "-o", "short", "--no-hostname"]
        stdout: SplitParser { onRead: line => root.said = [...root.said.slice(-29), line.replace(/^\w+ \d+ /, "")] }
    }
    readonly property var rows: what === "journal" ? said.slice(-opt("lines"))
        : what === "tasks" ? (Readings.r.top ?? []).slice(0, opt("lines")).map(t => t.name.slice(0, 20).padEnd(21) + (t.cpu * 100).toFixed(0).padStart(4) + "%  " + Readings.size(t.memory).padStart(9))
        : (Readings.r.links ?? []).slice(0, opt("lines")).map(l => l.what.padEnd(12) + l.to)
    readonly property string last: rows[rows.length - 1] ?? ""
    property int typed: 0
    onLastChanged: if (what === "journal") typed = 0
    Pulse { behind: root.still; wanted: root.what === "journal" && root.typed < root.last.length; onBeat: s => root.typed += Math.ceil(s * 160) }
    Label { text: root.what === "journal" ? "SYSTEM LOG" : root.what === "tasks" ? "PROGRAMS · " + (Readings.r.tasks ?? 0) + " RUNNING" : "CONNECTIONS"; font.pixelSize: root.size - 1; track: 2; color: root.tone }
    Column {
        y: root.size + 12; spacing: 2
        Repeater {
            model: root.rows.length
            Label {
                required property int index
                readonly property bool end: index === root.rows.length - 1 && root.what === "journal"
                width: root.width; height: root.size + 4; font.pixelSize: root.size; track: 0
                text: end && Motion.allowed ? root.rows[index].slice(0, root.typed) + (root.typed < root.last.length ? "▌" : "") : root.rows[index] ?? ""
                color: end || (index === 0 && root.what === "tasks") ? Theme.fg : Qt.alpha(Theme.fg, 0.6)
            }
        }
    }
}
