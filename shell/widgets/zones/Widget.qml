import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import Quickshell.Io

Base {
    id: root
    readonly property var places: opt("places").split(",").map(p => p.trim().split(/\s+/)).filter(p => p[0]).map(p => ({ zone: p[p.length - 1], name: p.slice(0, -1).join(" ") || p[0].split("/").pop().replace(/_/g, " ") }))
    property var off: [] // minutes from Greenwich, or null
    implicitWidth: opt("width"); implicitHeight: col.height
    onPlacesChanged: ask.restart()
    Timer { id: ask; interval: 200; running: true; onTriggered: job.running = true }
    Timer { interval: 600000; repeat: true; running: root.seen; onTriggered: job.running = true } // summer time comes and goes
    Process {
        id: job
        command: ["sh", "-c", 'for z in "$@"; do if [ -f "/usr/share/zoneinfo/$z" ]; then TZ="$z" date +%z; else echo "?"; fi; done', "sh", ...root.places.map(p => p.zone)]
        stdout: StdioCollector { onStreamFinished: root.off = text.trim().split("\n").map(z => z.length === 5 ? (z[0] === "-" ? -1 : 1) * (+z.slice(1, 3) * 60 + +z.slice(3)) : null) }
    }
    Column {
        id: col
        width: parent.width
        spacing: 7
        Title { width: parent.width; text: "World"; tone: root.tone }
        Repeater {
            model: root.places
            Item {
                id: one
                required property var modelData
                required property int index
                readonly property var off: root.off[index] ?? null
                // Asked for again with every minute of the clock.
                readonly property int at: { Clock.minute; if (off === null) return -1; const d = new Date(); return ((d.getUTCHours() * 60 + d.getUTCMinutes() + off) % 1440 + 1440) % 1440 }
                readonly property bool day: at >= 420 && at < 1140
                width: col.width; height: 28
                Label { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 80; text: one.modelData.name; font.pixelSize: 12; track: 0.3; color: Theme.fg }
                Label { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: one.at < 0 ? "no such place" : String(Math.floor(one.at / 60)).padStart(2, "0") + ":" + String(one.at % 60).padStart(2, "0"); font.pixelSize: one.at < 0 ? 10 : 17; track: 0; color: one.day ? Theme.amber : root.tone }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(root.tone, 0.14) }
                Rectangle { anchors.bottom: parent.bottom; visible: one.at >= 0; x: parent.width * one.at / 1440 - 2; width: 4; height: 1; color: one.day ? Theme.amber : root.tone }
            }
        }
    }
}
