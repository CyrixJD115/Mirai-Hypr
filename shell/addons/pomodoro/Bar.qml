import QtQuick
import qs.core
import qs.parts
import qs.addons

BarAddon {
    id: root
    readonly property var t: Pomodoro
    implicitWidth: row.implicitWidth
    Row {
        id: row
        anchors.centerIn: parent; spacing: 6
        Ring { anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; value: root.t.part; tone: root.t.resting ? Theme.mint : Theme.neon }
        Label { visible: root.t.on; text: root.t.words; color: root.t.resting ? Theme.mint : Theme.fg; font.pixelSize: 11 }
    }
    Binding { target: root.t; property: "work"; value: root.opt("work") }
    Binding { target: root.t; property: "rest"; value: root.opt("rest") }
    MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: root.t.toggle() }
}
