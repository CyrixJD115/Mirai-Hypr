import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    reads: true
    readonly property var what: [1, 2, 3, 4, 5, 6].map(i => opt("line" + i)).filter(k => k !== "none")
    implicitWidth: opt("width"); implicitHeight: col.height
    Column {
        id: col
        width: parent.width
        spacing: 6
        Repeater {
            model: root.what
            Item {
                id: one
                required property string modelData
                required property int index
                readonly property color tone: Readings.alarm(modelData) ? Theme.rose : index % 2 ? Theme.amber : root.tone
                width: col.width; height: root.opt("lines") ? 30 : 18
                Label { width: 62; anchors.verticalCenter: parent.verticalCenter; text: Readings.short_[one.modelData] ?? Readings.names[one.modelData] ?? ""; font.pixelSize: 10; track: 1.2 }
                Spark { visible: !!root.opt("lines"); x: 62; width: parent.width - 62 - 74; height: parent.height; reading: one.modelData; tone: one.tone }
                Label { width: 68; anchors { right: parent.right; verticalCenter: parent.verticalCenter } horizontalAlignment: Text.AlignRight; text: Readings.show(one.modelData); font.pixelSize: 14; track: 0; color: Theme.fg }
            }
        }
    }
}
