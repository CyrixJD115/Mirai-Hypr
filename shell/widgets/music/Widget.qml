import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import Quickshell.Widgets
import qs.island as Island
import qs.services as II

Base {
    id: root
    readonly property var p: Live.player
    hears: opt("waves") === true
    implicitWidth: line.width; implicitHeight: 110
    Row {
        id: line
        spacing: 20
        ClippingRectangle {
            visible: root.opt("cover")
            width: 110; height: 110; radius: 20; color: Qt.alpha(Theme.steel, 0.35)
            Image { anchors.fill: parent; source: root.p?.trackArtUrl ?? ""; sourceSize: Qt.size(220, 220); fillMode: Image.PreserveAspectCrop; asynchronous: true }
        }
        Column {
            width: 280
            spacing: 5
            Label { width: parent.width; text: root.p?.trackTitle || "Nothing playing"; color: Theme.fg; font.pixelSize: 18; track: 0 }
            Label { width: parent.width; text: root.p?.trackArtist || " "; font.pixelSize: 12; track: 0 }
            Row {
                x: -10
                TextButton { text: "󰒮"; size: 20; onClicked: II.MprisController.previous() }
                TextButton { text: Live.playing ? "󰏤" : "󰐊"; size: 24; on: true; onClicked: II.MprisController.togglePlaying() }
                TextButton { text: "󰒭"; size: 20; onClicked: II.MprisController.next() }
            }
            Island.Bars { visible: root.opt("waves"); height: 24; bar: 6; opacity: Live.playing ? 1 : 0.3 }
        }
    }
}
