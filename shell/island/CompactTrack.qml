pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.core
import qs.parts
import qs.modules.common.widgets

RowLayout {
    id: root
    signal search()
    spacing: 8

    ClippingRectangle {
        Layout.preferredWidth: 36
        Layout.preferredHeight: 36
        radius: Settings.o.hologram ? 4 : 12
        color: Qt.alpha(Theme.steel, 0.35)
        Image {
            id: cover
            anchors.fill: parent
            source: Live.player?.trackArtUrl ?? ""
            sourceSize: Qt.size(72, 72)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        MaterialSymbol {
            anchors.centerIn: parent
            visible: cover.status !== Image.Ready
            text: "music_note"
            iconSize: 22
            color: Theme.neon
        }
    }
    MouseArea {
        id: title
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.fillHeight: true
        cursorShape: Qt.IBeamCursor
        hoverEnabled: true
        onClicked: root.search()
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            Label {
                width: parent.width
                text: Live.player?.trackTitle || Live.player?.identity || "Now playing"
                color: title.containsMouse ? Theme.neon : Theme.fg
                font.pixelSize: 14
                track: 0
            }
            Label {
                width: parent.width
                text: Live.player?.trackArtist || Live.player?.identity || ""
                visible: !!text
                track: 0
            }
        }
        StyledToolTip {
            alternativeVisibleCondition: title.containsMouse
            extraVisibleCondition: false
            delay: 450
            text: "Type or click to search"
        }
    }
    Bars {
        visible: root.width >= 307 && Live.cfg.visualizer && Live.playing && Live.bars.length > 0
        Layout.preferredHeight: 22
        spacing: 1
        bar: 2
    }
    PlaybackControls { skip: root.width >= 255 }
}
