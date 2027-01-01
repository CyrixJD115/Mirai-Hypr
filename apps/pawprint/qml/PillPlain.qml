import QtQuick

// The same without layers: a small window of its own.
Window {
    id: root
    default property alias content: inside.data
    property string name
    property string edge: "bottom"
    property real off: 10
    property size room: Qt.size(372, 60)
    property bool keys: false
    title: "Pawprint films"
    width: room.width + 28; height: room.height + 28
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    Item { id: inside; x: 14; y: 14; width: root.room.width; height: root.room.height }
}
