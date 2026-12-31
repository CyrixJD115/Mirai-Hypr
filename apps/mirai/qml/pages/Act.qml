import QtQuick
import ".."

// Words, and what can be done about them: beside each other, or one below the
// other where there is no room for both.
Item {
    id: root
    default property alias content: right.data
    property string title: ""
    property string help: ""
    property color tone: Look.fg
    property int size: 14
    /// As much as the words want, without asking for a line of their own.
    readonly property real need: Math.min(260, Math.max(title ? name.implicitWidth : 0, help ? 200 : 0))
    readonly property bool below: right.width > 60 && width - right.width - 20 < need
    width: parent?.width ?? 0
    implicitHeight: below ? names.height + 10 + right.height : Math.max(names.height, right.height, 22)
    height: implicitHeight
    Column {
        id: names
        y: root.below ? 0 : (root.height - height) / 2
        width: root.below ? root.width : root.width - right.width - (right.width > 0 ? 20 : 0)
        spacing: 4
        Words { id: name; visible: text; width: parent.width; text: root.title; color: root.tone; font.pixelSize: root.size; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
        Words { visible: text; width: parent.width; text: root.help; color: Look.dim; font.pixelSize: 11; wrapMode: Text.Wrap; lineHeight: 1.25 }
    }
    Row { id: right; x: root.below ? 0 : root.width - width; y: root.below ? root.height - height : (root.height - height) / 2; spacing: 6 }
}
