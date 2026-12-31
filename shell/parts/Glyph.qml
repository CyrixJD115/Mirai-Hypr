import QtQuick
import qs.core
import qs.modules.common.widgets

// A button that is only a sign. `symbol` is a name from fonts.google.com/icons.
Item {
    id: root
    property alias symbol: sign.text
    property real size: 20
    property bool on: false
    property bool danger: false
    readonly property bool hovered: area.containsMouse
    property color tone: danger ? Theme.rose : Theme.neon
    signal clicked()
    implicitWidth: size + 12; implicitHeight: size + 12
    opacity: enabled ? 1 : 0.35
    Rectangle { radius: Style.between(0, 10); anchors.fill: parent; color: Qt.alpha(root.tone, area.pressed ? 0.24 : root.on ? 0.14 : area.containsMouse ? 0.08 : 0); border { width: 1; color: Qt.alpha(root.tone, root.on ? 0.5 : area.containsMouse ? 0.3 : 0) } }
    MaterialSymbol { id: sign; anchors.centerIn: parent; iconSize: root.size; fill: root.on ? 1 : 0; color: root.on || area.containsMouse ? root.tone : Theme.fg }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: Sounds.play("hover"); onClicked: { Sounds.play("press"); root.clicked() } }
}
