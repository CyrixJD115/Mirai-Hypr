import QtQuick
import qs.core

// A named line that fills up. With `reading`, it shows one of the live numbers
// of this computer by itself (their names are in core/Readings.qml).
Item {
    id: root
    property string reading: ""
    property string name: reading ? Readings.names[reading] ?? "" : ""
    property string said: reading ? Readings.show(reading) : Math.round(value * 100) + "%"
    property real value: reading ? Readings.level(reading) : 0
    property color tone: Theme.neon
    implicitWidth: 220; implicitHeight: 28
    Label { width: parent.width - about.width - 10; text: root.name; font.pixelSize: 11; track: 0.4; color: Theme.fg }
    Label { id: about; anchors.right: parent.right; text: root.said; font.pixelSize: 11; track: 0 }
    Rectangle { radius: Style.between(0, 1); anchors.bottom: parent.bottom; anchors.bottomMargin: 6; width: parent.width; height: 2; color: Qt.alpha(root.tone, 0.16) }
    Rectangle { radius: Style.between(0, 1); anchors.bottom: parent.bottom; anchors.bottomMargin: 6; width: parent.width * Math.max(0, Math.min(1, root.value)); height: 2; color: root.reading && Readings.alarm(root.reading) ? Theme.rose : root.tone }
}
