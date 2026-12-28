pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.core
import qs.parts

RowLayout {
    id: root
    property bool timestamps: false
    readonly property var player: Live.player
    readonly property real duration: Math.max(0, player?.length ?? 0)
    readonly property real position: Math.max(0, Math.min(duration, player?.position ?? 0))
    spacing: 12
    height: 16

    Label {
        visible: root.timestamps
        text: Live.span(line.pressed ? line.fraction * root.duration : root.position)
        track: 0
    }
    MouseArea {
        id: line
        Layout.fillWidth: true
        Layout.fillHeight: true
        readonly property bool seekable: !!root.player?.canSeek && root.duration > 0
        readonly property real fraction: pressed ? Math.min(1, Math.max(0, mouseX / width))
            : root.duration ? root.position / root.duration : 0
        enabled: seekable
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        onReleased: event => {
            if (seekable) root.player.position = Math.min(1, Math.max(0, event.x / width)) * root.duration
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 3
            radius: 2
            color: Qt.alpha(Theme.steel, 0.6)
            Rectangle {
                width: parent.width * line.fraction
                height: parent.height
                radius: 2
                color: Theme.neon
            }
            Rectangle {
                visible: line.seekable
                anchors.verticalCenter: parent.verticalCenter
                width: line.containsMouse || line.pressed ? 11 : 8
                height: width
                x: (parent.width - width) * line.fraction
                radius: width / 2
                color: Theme.fg
            }
        }
    }
    Label { visible: root.timestamps; text: Live.span(root.duration); track: 0 }
}
