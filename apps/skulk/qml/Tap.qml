import QtQuick
import "."

// Something to press. `on` when it is switched on.
Rectangle {
    id: root
    property string text: ""
    property bool on: false
    property color tone: Look.accent
    property string hint: ""
    signal tapped
    implicitWidth: label.implicitWidth + 20; implicitHeight: 26
    radius: 3
    opacity: enabled ? 1 : 0.4
    color: Qt.alpha(tone, on ? 0.22 : area.containsMouse || activeFocus ? 0.13 : 0.05)
    border { width: 1; color: Qt.alpha(tone, on || activeFocus ? 0.75 : 0.25) }
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: tapped()
    Keys.onReturnPressed: tapped()
    Keys.onSpacePressed: tapped()
    Words { id: label; anchors.centerIn: parent; width: Math.min(implicitWidth, root.width - 8); horizontalAlignment: Text.AlignHCenter; text: root.text; font.pixelSize: 13; color: root.on ? Look.fg : Qt.tint(Look.dim, Qt.alpha(root.tone, 0.4)) }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.tapped() }
}
