import QtQuick
import qs.core

// The sound, as it is heard.
Row {
    id: root
    property real bar: 2.5
    spacing: 2
    Repeater {
        model: 14
        Rectangle {
            required property int index
            anchors.verticalCenter: parent.verticalCenter
            width: root.bar; radius: root.bar / 2
            height: Math.max(root.bar, root.height * (Live.bars[index] ?? 0) / 100)
            color: Qt.tint(Theme.neon, Qt.alpha(Theme.violet, index / 16))
        }
    }
}
