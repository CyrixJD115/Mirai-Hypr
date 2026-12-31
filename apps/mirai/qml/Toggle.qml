import QtQuick

Tap {
    id: root
    property bool on: false
    implicitWidth: 40; implicitHeight: 22
    Accessible.role: Accessible.CheckBox
    Accessible.checked: on
    Rectangle {
        anchors.fill: parent
        radius: Look.round(11)
        color: !Look.filled ? Look.fade(Look.accent, root.on ? 0.2 : root.hot ? 0.07 : 0) : root.on ? Look.fade(Look.accent, 0.9) : Look.fade(Look.line, root.hot ? 0.6 : 0.4)
        border { width: 1; color: root.activeFocus ? (Look.filled ? Look.fg : Look.accent) : root.on ? Look.accent : Look.fade(Look.line, Look.filled ? 0.4 : 1) }
        Behavior on color { ColorAnimation { duration: Look.quick } }
        Rectangle {
            id: knob
            x: root.on ? 22 : 4; y: 4
            width: 14; height: 14
            radius: Look.round(7)
            color: !root.on ? Look.dim : Look.filled ? Look.ink : Look.accent
            Behavior on x { NumberAnimation { duration: Look.quick; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Look.quick } }
            Rectangle { anchors { fill: parent; margins: -3 } z: -1; radius: Look.round(10); color: Look.fade(Look.accent, root.on && !Look.filled ? 0.22 : 0) }
        }
    }
}
