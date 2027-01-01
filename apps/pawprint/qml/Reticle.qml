import QtQuick
import "../den"

// The line round what is chosen. It is always exactly that place, so it has no round corners.
Item {
    id: root
    property color tone: Look.accent
    property real strong: 1
    component Edge: Rectangle { color: Look.fade(root.tone, 0.85 * root.strong) }
    Edge { x: -1; y: -1; width: parent.width + 2; height: 1 }
    Edge { x: -1; y: parent.height; width: parent.width + 2; height: 1 }
    Edge { x: -1; width: 1; height: parent.height }
    Edge { x: parent.width; width: 1; height: parent.height }
    Repeater {
        model: 4
        Item {
            id: corner
            required property int index
            readonly property real long: Math.max(0, Math.min(18, root.width / 3, root.height / 3))
            x: index % 2 ? root.width + 2 : -2; y: index > 1 ? root.height + 2 : -2
            scale: 1
            Rectangle { x: corner.index % 2 ? -width : 0; y: corner.index > 1 ? -height : 0; width: corner.long; height: 3; color: root.tone; opacity: root.strong }
            Rectangle { x: corner.index % 2 ? -width : 0; y: corner.index > 1 ? -height : 0; width: 3; height: corner.long; color: root.tone; opacity: root.strong }
        }
    }
}
