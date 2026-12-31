import QtQuick
import Quickshell.Services.Mpris
import qs
import qs.core
import qs.parts as Mirai
import qs.services
import qs.modules.common
import qs.modules.common.functions

// What plays, with a ring for how far it is. A click opens the controls, a middle
// click pauses, the wheel is its volume, the buttons at the side change the song.
BitPart {
    id: root
    readonly property var player: MprisController.activePlayer
    readonly property bool playing: player?.playbackState === MprisPlaybackState.Playing
    readonly property bool any: !!player && (player.trackTitle ?? "") !== ""
    readonly property string song: any ? StringUtils.cleanMusicTitle(player.trackTitle) || player.trackTitle : "Nothing plays"
    readonly property string artist: any && opt("artist") ? player.trackArtist ?? "" : ""
    // In steps of a pixel of the ring: nothing is drawn for less.
    readonly property real steps: details.open ? 1000 : Math.round(size * 3)
    readonly property real part: any && player.length > 0 ? Math.round(Math.max(0, Math.min(1, player.position / player.length)) * steps) / steps : 0
    readonly property bool elsewhere: Live.hasSong && Config.options.island.enable && Config.options.island.media
    readonly property bool two: deep && artist !== ""
    readonly property real size: Math.round(Math.min(host.thick - 8, (deep ? 27 : 22) * unit))
    wanted: (any || opt("idle")) && (opt("island") || !elsewhere)
    implicitWidth: vertical ? size : Math.min(room, opt("width"), size + 8 + Math.ceil(Math.max(top.wide, two ? below.wide : 0)) + 2)
    implicitHeight: vertical ? size + (upright ? 6 + turned.width : 0) : size
    readonly property bool upright: vertical && any && opt("width") > 80
    Accessible.role: Accessible.Button
    Accessible.name: song + (artist ? ", " + artist : "")

    Timer { interval: details.open ? 1000 : 2000; repeat: true; running: root.awake && root.wanted && root.playing; onTriggered: root.player.positionChanged() }
    onClicked: button => {
        if (button === Qt.MiddleButton) MprisController.togglePlaying();
        else if (button === Qt.LeftButton) GlobalStates.mediaControlsOpen = !GlobalStates.mediaControlsOpen;
    }
    onScrolled: up => { if (MprisController.canChangeVolume) player.volume = Math.max(0, Math.min(1, player.volume + (up ? 0.05 : -0.05))) }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.BackButton | Qt.ForwardButton; onClicked: event => { if (event.button === Qt.BackButton) MprisController.previous(); else MprisController.next() } }

    BitRing {
        id: ring
        y: root.vertical ? 0 : (parent.height - height) / 2
        x: root.vertical ? (parent.width - width) / 2 : 0
        width: root.size; height: root.size; thickness: Math.max(1.5, root.size / 13)
        value: root.part
        tone: root.playing ? root.tone : Theme.dim
        Behavior on tone { ColorAnimation { duration: Theme.slow } }
        track: Qt.alpha(root.tone, 0.2)
        BitSign { anchors.centerIn: parent; symbol: !root.any ? "music_off" : root.playing ? root.pointed ? "pause" : "music_note" : root.pointed ? "play_arrow" : "pause"; fill: 1; size: Math.round(root.size * 0.56); color: root.playing ? Theme.fg : Theme.dim }
    }
    Column {
        visible: !root.vertical
        x: root.size + 8; width: Math.max(0, root.width - x)
        anchors.verticalCenter: parent.verticalCenter
        spacing: -2
        BitSwap { id: top; width: parent.width; text: root.two || !root.artist ? root.song : root.song + " · " + root.artist; size: root.mid; color: root.any ? Theme.fg : Theme.dim; moving: root.awake }
        BitSwap { id: below; visible: root.two; width: parent.width; text: root.artist; size: root.small; track: 0.6; color: root.tone; moving: root.awake }
    }
    Item { // on its side
        visible: root.upright
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.size + 6; height: turned.width; width: turned.height
        BitSwap {
            id: turned
            anchors.centerIn: parent
            width: Math.min(wide, root.opt("width") - root.size - 6)
            rotation: root.host.far ? 90 : -90
            text: root.song + (root.artist ? " · " + root.artist : ""); size: root.mid; moving: root.awake
        }
    }

    BitPopup {
        id: details
        target: root; tone: root.tone; wait: 380
        wanted: root.curious && root.any && !GlobalStates.mediaControlsOpen
        Row {
            spacing: 14
            Rectangle {
                radius: Style.between(0, 8)
                width: 84; height: 84
                color: Qt.alpha(root.tone, 0.08); border { width: 1; color: Qt.alpha(root.tone, 0.4) }
                BitSign { anchors.centerIn: parent; visible: art.status !== Image.Ready; symbol: "album"; size: 38; color: Qt.alpha(root.tone, 0.6) }
                Image { id: art; anchors.fill: parent; anchors.margins: 1; source: root.player?.trackArtUrl ?? ""; sourceSize: Qt.size(168, 168); fillMode: Image.PreserveAspectCrop; asynchronous: true; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.slow } } }
            }
            Column {
                width: 220; spacing: 3
                BitSwap { width: parent.width; text: root.song; size: 14; color: Theme.fg }
                BitSwap { width: parent.width; text: [root.player?.trackArtist, root.player?.trackAlbum].filter(Boolean).join(" · "); size: 11; color: Theme.dim }
                Row {
                    x: -6
                    Mirai.Glyph { symbol: "skip_previous"; enabled: MprisController.canGoPrevious; onClicked: MprisController.previous() }
                    Mirai.Glyph { symbol: root.playing ? "pause" : "play_arrow"; enabled: MprisController.canTogglePlaying; onClicked: MprisController.togglePlaying() }
                    Mirai.Glyph { symbol: "skip_next"; enabled: MprisController.canGoNext; onClicked: MprisController.next() }
                }
                Item {
                    visible: (root.player?.length ?? 0) > 0
                    width: parent.width; height: 14
                    Mirai.Label { id: ends; anchors.right: parent.right; height: parent.height; track: 0; font.pixelSize: 10; text: Live.span(root.player?.position ?? 0) + " / " + Live.span(root.player?.length ?? 0) }
                    Rectangle { id: rail; anchors.verticalCenter: parent.verticalCenter; width: parent.width - ends.width - 10; height: 2; color: Qt.alpha(root.tone, 0.18) }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: rail.width * root.part; height: 2; color: root.tone; Behavior on width { NumberAnimation { duration: Theme.fast } } }
                }
            }
        }
    }
}
