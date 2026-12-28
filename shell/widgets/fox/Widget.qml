import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    implicitWidth: opt("size"); implicitHeight: opt("size")
    Ring { visible: root.opt("ring"); anchors.fill: parent; segments: 48; thickness: Math.max(2, root.width / 60); value: Sys.cpu; tone: root.tone }
    Image {
        id: mark
        anchors.centerIn: parent; width: root.width * 0.8; height: width
        source: Quickshell.shellPath("assets/furarchy-mark.png"); sourceSize: Qt.size(width * 1.5, width * 1.5); mipmap: true
        Pulse { behind: root.still; onBeat: dt => mark.rotation = (mark.rotation + dt * (5 + Sys.cpu * 80)) % 360 }
    }
}
