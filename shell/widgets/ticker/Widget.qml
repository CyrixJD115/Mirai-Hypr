import QtQuick
import qs.modules.common
import qs.core
import qs.parts
import qs.widgets
import qs.services as II

Base {
    id: root
    reads: opt("numbers")
    readonly property int letters: opt("size") ?? 14
    implicitWidth: opt("width") ?? 700; implicitHeight: letters + 18
    readonly property var player: II.MprisController.activePlayer
    readonly property string words: [
        opt("words"),
        ...(opt("weather") ? II.Weather.all.filter(p => p.ready).map(p => p.city + " " + p.temp + " " + p.description) : []),
        opt("media") && player?.trackTitle ? "♪ " + player.trackTitle + (player.trackArtist ? " · " + player.trackArtist : "") : "",
        ...(opt("numbers") ? ["cpu", "memory", "gpu", "heat", "down", "up", "battery"].map(k => Readings.names[k] + " " + Readings.show(k)) : [])
    ].filter(s => s).join("   ◆   ") + "   ◆   "
    property real at: 0
    Pulse { behind: root.still; onBeat: s => root.at = (root.at + s * root.opt("speed")) % Math.max(1, one.implicitWidth) }
    Rectangle { width: parent.width; height: 1; color: Qt.alpha(root.tone, 0.5) }
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(root.tone, 0.5) }
    Item {
        anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
        clip: true
        Row { x: -root.at; anchors.verticalCenter: parent.verticalCenter; Repeater { model: one.implicitWidth <= 0 ? 1 : 1 + Math.ceil(root.width / Math.max(200, one.implicitWidth)); Text { text: root.words; color: Theme.fg; font { family: Appearance.font.family.label; pixelSize: root.letters; letterSpacing: 1.5 * Style.track / 1.4; capitalization: Style.caps ? Font.AllUppercase : Font.MixedCase } } } }
        Text { id: one; visible: false; text: root.words; font { family: Appearance.font.family.label; pixelSize: root.letters; letterSpacing: 1.5 * Style.track / 1.4; capitalization: Style.caps ? Font.AllUppercase : Font.MixedCase } }
    }
    Label { anchors { left: parent.left; verticalCenter: parent.verticalCenter } text: "◀"; font.pixelSize: 9; color: root.tone }
    Label { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: "▶"; font.pixelSize: 9; color: root.tone }
}
