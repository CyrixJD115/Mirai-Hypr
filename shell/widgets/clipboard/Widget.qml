import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import qs.services as II

Base {
    id: root
    implicitWidth: opt("width"); implicitHeight: col.height
    Component.onCompleted: II.Cliphist.refresh()
    HoverHandler { id: near }
    Column {
        id: col
        width: parent.width
        spacing: 2
        Title { width: parent.width; text: "Clipboard"; tone: root.tone; side: II.Cliphist.entries.length + " kept" }
        Repeater {
            model: II.Cliphist.entries.slice(0, root.opt("count"))
            Item {
                id: one
                required property string modelData
                readonly property bool picture: II.Cliphist.entryIsImage(modelData)
                readonly property string words: modelData.replace(/^\d+\t/, "").trim()
                width: col.width; height: 26
                Rectangle { radius: Style.between(0, 7); anchors.fill: parent; color: Qt.alpha(root.tone, over.containsMouse ? 0.1 : 0) }
                Rectangle { width: 1; height: parent.height; color: Qt.alpha(root.tone, over.containsMouse ? 0.9 : 0.25) }
                Label { anchors { fill: parent; leftMargin: 10; rightMargin: 8 } track: 0; font.pixelSize: 12; color: Theme.fg; text: one.picture ? "a picture" : root.opt("hide") && !near.hovered ? "•".repeat(Math.min(24, one.words.length)) : one.words }
                MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Sounds.play("press"); II.Cliphist.copy(one.modelData) } }
            }
        }
    }
}
