import QtQuick

// A name, a sliding control and its value, all in one line.
Item {
    id: root
    property string name: ""
    property var range: [0, 100, 1] // least, most, step
    property real value: 0
    property var says: v => Math.round(v)
    property real label: 96
    property alias bar: bar
    signal moved(real value)
    width: parent?.width ?? 0
    implicitHeight: 24
    height: implicitHeight
    Words { width: root.label; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: root.name; color: Look.dim }
    Slide {
        id: bar
        x: root.label + 12; width: Math.max(40, root.width - x - 82)
        anchors.verticalCenter: parent.verticalCenter
        from: root.range[0]; to: root.range[1]; step: root.range[2]; value: root.value
        Accessible.name: root.name
        onMoved: v => root.moved(v)
    }
    Words { mono: true; width: 70; anchors { right: parent.right; verticalCenter: parent.verticalCenter } horizontalAlignment: Text.AlignRight; text: root.says(bar.shown) }
}
