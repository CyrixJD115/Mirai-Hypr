import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import Quickshell.Widgets

Base {
    id: root
    readonly property string file: opt("file")
    implicitWidth: opt("width"); implicitHeight: pic.implicitHeight > 0 ? width * pic.implicitHeight / pic.implicitWidth : width * 0.6
    ClippingRectangle {
        anchors.fill: parent
        radius: Math.min(root.opt("round"), Math.min(width, height) / 2)
        color: Qt.alpha(Theme.bg, 0.5)
        border { width: root.opt("frame") ? 2 : 0; color: root.tone }
        AnimatedImage { id: pic; anchors.fill: parent; source: root.file ? "file://" + root.file : ""; playing: !root.still; asynchronous: true; fillMode: Image.PreserveAspectCrop }
        Label { anchors.centerIn: parent; visible: !root.file; text: "Choose a picture in Den"; track: 0 }
    }
}
