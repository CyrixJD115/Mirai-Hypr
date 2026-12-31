import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import qs.services as II

Base {
    id: root
    implicitWidth: 280; implicitHeight: col.height
    readonly property var open: II.Todo.list.map((t, i) => ({ text: t.content, done: t.done, i })).filter(t => !t.done)
    Column {
        id: col
        width: parent.width
        spacing: 8
        Label { sign: true; text: "To do"; track: 3; color: root.tone }
        Label { visible: root.open.length === 0; text: "All done."; track: 0 }
        Repeater {
            model: root.open.slice(0, root.opt("count"))
            Item {
                id: task
                required property var modelData
                width: col.width; height: words.height
                Rectangle { width: 15; height: 15; radius: 8; y: 2; color: Qt.alpha(root.tone, over.hovered ? 0.5 : 0); border { width: 1.5; color: root.tone } }
                Label { id: words; x: 26; width: parent.width - 26; text: task.modelData.text; wrapMode: Text.Wrap; track: 0; font.pixelSize: 14; color: Theme.fg }
                HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: II.Todo.markDone(task.modelData.i) }
            }
        }
    }
}
