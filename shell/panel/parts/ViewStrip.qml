import QtQuick
import qs.core

// A row that may be longer than its room: it then slides so that what counts is
// in sight, and an end that hides something fades to a mark.
Item {
    id: root
    required property bool vertical
    property real length: 0
    property real from: 0 // what has to be seen
    property real to: 0
    property bool still: false
    property color tone: Theme.neon
    default property alias content: inside.data
    readonly property real seen: vertical ? height : width
    readonly property real most: Math.max(0, length - seen)
    readonly property real want: most <= 0.5 ? 0 : Math.max(0, Math.min(most, (from + to) / 2 - seen / 2))
    property real offset: 0
    Binding on offset { value: root.want; when: !root.still; restoreMode: Binding.RestoreNone }
    Behavior on offset { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
    clip: most > 0.5
    Item {
        id: inside
        x: root.vertical ? 0 : -root.offset; y: root.vertical ? -root.offset : 0
        width: root.vertical ? root.width : Math.max(root.length, root.width); height: root.vertical ? Math.max(root.length, root.height) : root.height
    }
    component End: Rectangle {
        property bool more: false
        property bool last: false
        opacity: more ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        width: root.vertical ? root.width : 12; height: root.vertical ? 12 : root.height
        x: !root.vertical && last ? root.width - width : 0; y: root.vertical && last ? root.height - height : 0
        gradient: Gradient {
            orientation: root.vertical ? Gradient.Vertical : Gradient.Horizontal
            GradientStop { position: 0; color: Qt.alpha(Theme.ink, last ? 0 : 0.9) }
            GradientStop { position: 1; color: Qt.alpha(Theme.ink, last ? 0.9 : 0) }
        }
        Rectangle { width: root.vertical ? 10 : 2; height: root.vertical ? 2 : 10; anchors.verticalCenter: root.vertical ? undefined : parent.verticalCenter; anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
            x: !root.vertical && parent.last ? parent.width - 2 : 0; y: root.vertical && parent.last ? parent.height - 2 : 0; color: root.tone }
    }
    End { more: root.offset > 2 }
    End { more: root.offset < root.most - 2; last: true }
}
