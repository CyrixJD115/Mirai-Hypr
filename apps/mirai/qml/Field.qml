import QtQuick

// Something that is no setting of the catalogue, but looks like one: what it is
// called on the left, what belongs to it on the right.
Item {
    id: root
    default property alias content: right.data
    property string title: ""
    property string help: ""
    property color tone: Look.fg
    property int lines: 3
    width: parent?.width ?? 0
    implicitHeight: Math.max(names.height, right.height, 22)
    height: implicitHeight
    Column {
        id: names
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(80, root.width - right.width - (right.width > 0 ? 20 : 0))
        spacing: 3
        Words { width: parent.width; text: root.title; color: root.tone; font.pixelSize: 14; elide: Text.ElideRight }
        Words { visible: text; width: parent.width; text: root.help; color: Look.dim; font.pixelSize: 11; wrapMode: Text.WordWrap; lineHeight: 1.2; maximumLineCount: root.lines; elide: Text.ElideRight }
    }
    Row { id: right; anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 6 }
}
