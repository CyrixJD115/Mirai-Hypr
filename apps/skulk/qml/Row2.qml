import QtQuick
import "."

// One line of a list: a mark, a name, what is known about it, and numbers.
Rectangle {
    id: root
    property string name: ""
    property string more: ""
    property string num: ""
    property string num2: ""
    property color tone: Look.accent
    property bool on: false
    property bool dim: false
    property real level: 0
    signal tapped
    width: ListView.view ? ListView.view.width : parent.width; height: 42
    color: Qt.alpha(tone, on ? 0.2 : area.containsMouse ? 0.1 : 0)
    opacity: dim ? 0.5 : 1
    Accessible.role: Accessible.ListItem
    Accessible.name: name + ", " + more + ", " + num
    Rectangle { width: 3; height: parent.height - 12; y: 6; color: root.tone; opacity: 0.85 }
    Rectangle { x: 3; anchors.bottom: parent.bottom; height: 1; width: (parent.width - 3) * root.level; color: root.tone; opacity: 0.8 }
    Words { x: 12; y: 3; width: parent.width - r1.width - 24; text: root.name; font.pixelSize: 15; font.weight: Font.DemiBold }
    Words { x: 12; y: 21; width: parent.width - r2.width - 24; text: root.more; font.pixelSize: 12; color: Look.dim }
    Words { id: r1; anchors.right: parent.right; anchors.rightMargin: 6; y: 3; text: root.num; font.pixelSize: 13; color: root.tone }
    Words { id: r2; anchors.right: parent.right; anchors.rightMargin: 6; y: 21; text: root.num2; font.pixelSize: 12; color: Look.dim }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.tapped() }
}
