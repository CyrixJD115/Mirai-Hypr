import QtQuick
import qs.core
import qs.modules.common.widgets

// Something that is on or off: a sign with a word under it.
Item {
    id: root
    property alias symbol: sign.text
    property alias text: word.text
    property bool on: false
    property color tone: Theme.neon
    signal clicked()
    implicitWidth: 74; implicitHeight: 58
    opacity: enabled ? 1 : 0.35
    Rectangle { radius: Style.between(0, 14); anchors.fill: parent; color: Qt.alpha(root.tone, root.on ? 0.13 : area.containsMouse ? 0.06 : 0.02); border { width: 1; color: Qt.alpha(root.tone, root.on ? 0.6 : area.containsMouse ? 0.35 : 0.14) } Behavior on color { ColorAnimation { duration: Theme.fast } } }
    Rectangle { visible: root.on && Style.cut > 0; width: 12; height: 1; color: Theme.amber }
    Rectangle { visible: root.on && Style.cut > 0; width: 1; height: 12; color: Theme.amber }
    MaterialSymbol { id: sign; anchors.horizontalCenter: parent.horizontalCenter; y: 9; iconSize: 22; fill: root.on ? 1 : 0; color: root.on ? root.tone : Theme.fg }
    Label { id: word; anchors { bottom: parent.bottom; bottomMargin: 7 } x: 4; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 9; track: 0.3; color: root.on ? Theme.fg : Theme.dim }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: Sounds.play("hover"); onClicked: { Sounds.play(root.on ? "off" : "on"); root.clicked() } }
}
