import QtQuick
import "."

ListView {
    id: root
    property string empty: ""
    clip: true; boundsBehavior: Flickable.StopAtBounds; spacing: 1
    Rectangle { parent: root; anchors.right: parent.right; width: 2; radius: 1; color: Look.accent; opacity: 0.4; visible: root.contentHeight > root.height; height: root.height * root.visibleArea.heightRatio; y: root.height * root.visibleArea.yPosition }
    Words { parent: root; anchors.centerIn: parent; width: parent.width - 30; wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter; visible: root.count === 0; text: root.empty; color: Look.dim }
}
