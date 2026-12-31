import QtQuick
import ".."

// Keys as they look on a keyboard: a cap on its base, lit when it is held.
Row {
    id: root
    property var caps: []
    property real size: 12
    property bool lit: false
    /// Which of them light up by themselves.
    property var held: null
    property color tone: Look.accent
    spacing: Math.round(size * 0.35)
    Accessible.role: Accessible.StaticText
    Accessible.name: caps.join(" + ")
    Repeater {
        model: root.caps.length
        Item {
            id: cap
            required property int index
            readonly property string sign: root.caps[index] ?? ""
            readonly property bool on: root.held ? root.held.includes(sign) : root.lit
            readonly property real deep: Math.max(2, Math.round(root.size / 6))
            width: Math.max(height - 1, words.implicitWidth + root.size * 1.35); height: Math.round(root.size * 2) + deep
            Rectangle { // what it stands on
                anchors.fill: parent
                radius: Look.round(root.size * 0.5)
                color: Look.fade(cap.on ? root.tone : Look.line, cap.on ? 0.5 : 0.55)
                Behavior on color { ColorAnimation { duration: Look.quick } }
            }
            Rectangle {
                width: parent.width; height: parent.height - cap.deep
                y: cap.on ? cap.deep * 0.6 : 0
                Behavior on y { NumberAnimation { duration: Look.quick; easing.type: Easing.OutCubic } }
                radius: Look.round(root.size * 0.5)
                color: Look.mix(Look.mix(Look.bg, Look.line, 0.22), root.tone, cap.on ? 0.28 : 0)
                border { width: 1; color: Look.fade(cap.on ? root.tone : Look.line, cap.on ? 0.95 : 0.9) }
                Behavior on color { ColorAnimation { duration: Look.quick } }
                Behavior on border.color { ColorAnimation { duration: Look.quick } }
                Words { id: words; anchors.centerIn: parent; mono: true; text: cap.sign; color: cap.on ? root.tone : Look.fg; font.pixelSize: root.size }
            }
        }
    }
}
