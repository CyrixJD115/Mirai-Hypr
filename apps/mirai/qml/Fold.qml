import QtQuick

// What comes and goes makes room and gives it back, instead of popping up.
Item {
    id: root
    default property alias content: inside.data
    property bool shown: true
    property real a: shown ? 1 : 0
    Behavior on a { NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } }
    width: parent?.width ?? 0
    implicitHeight: inside.childrenRect.height * a
    height: implicitHeight
    opacity: a
    clip: a < 1
    visible: a > 0
    enabled: shown
    Item { id: inside; width: parent.width; height: childrenRect.height }
}
