import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import Quickshell.Io

Base {
    id: root
    property string said: "…"
    implicitWidth: Math.max(80, col.width); implicitHeight: col.height
    Process { id: job; command: ["sh", "-c", root.opt("command")]; stdout: StdioCollector { onStreamFinished: root.said = text.trim().slice(0, 4000) } }
    Timer { interval: root.opt("every") * 1000; repeat: true; running: !root.still; triggeredOnStart: true; onTriggered: job.running = true }
    Column {
        id: col
        spacing: 8
        Label { visible: text; text: root.opt("title"); track: 3; color: root.tone }
        Label { text: root.said; track: 0; elide: Text.ElideNone; font.pixelSize: root.opt("size"); color: Theme.fg }
    }
}
