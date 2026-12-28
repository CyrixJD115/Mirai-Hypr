import QtQuick
import qs.core

// Clip the moving edge around a full-size item. Child anchors, text wrapping,
// hit testing and scroll positions stay fixed as the frame grows. No texture
// capture or extra render pass, and the clip is retired at rest.
Item {
    id: root
    required property Item frame
    default property alias content: body.data
    property bool active: Settings.o.hologram
    anchors.fill: parent

    readonly property real fraction: active ? frame.travel : 1
    readonly property bool vertical: frame.revealVertical
    readonly property bool centered: frame.centered
    opacity: active ? frame.near : 1

    Item {
        id: shutter
        visible: root.opacity > 0 && root.fraction > 0
        clip: root.fraction < 1
        width: root.width * (root.vertical ? 1 : root.fraction)
        height: root.height * (root.vertical ? root.fraction : 1)
        x: root.centered ? (root.width - width) / 2 : 0
        y: root.centered ? (root.height - height) / 2 : 0
        Item {
            id: body
            x: -shutter.x
            y: -shutter.y
            width: root.width
            height: root.height
        }
    }
}
