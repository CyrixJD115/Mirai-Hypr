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
        color: Look.fade(Look.accent, root.on ? 0.2 : root.hot ? 0.07 : 0)
        border { width: 1; color: root.on || root.activeFocus ? Look.accent : Look.line }
        Behavior on color { ColorAnimation { duration: Look.quick } }
        Rectangle {
            id: knob
            x: root.on ? 22 : 4; y: 4
            width: 14; height: 14
            radius: Look.round(7)
            color: root.on ? Look.accent : Look.dim
            Behavior on x { NumberAnimation { duration: Look.quick; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Look.quick } }
            Rectangle { anchors { fill: parent; margins: -3 } z: -1; radius: Look.round(10); color: Look.fade(Look.accent, root.on ? 0.22 : 0) }
        }
    }
}
