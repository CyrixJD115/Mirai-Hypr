pragma ComponentBehavior: Bound
import QtQuick
import qs.core
import qs.services

Row {
    id: root
    property bool skip: true
    spacing: 1
    IslandButton {
        visible: root.skip
        implicitWidth: 32
        symbol: "skip_previous"
        hint: "Previous track"
        enabled: MprisController.canGoPrevious
        onClicked: MprisController.previous()
    }
    IslandButton {
        implicitWidth: 38
        selected: true
        symbol: Live.playing ? "pause" : "play_arrow"
        hint: Live.playing ? "Pause" : "Play"
        enabled: MprisController.canTogglePlaying
        onClicked: MprisController.togglePlaying()
    }
    IslandButton {
        visible: root.skip
        implicitWidth: 32
        symbol: "skip_next"
        hint: "Next track"
        enabled: MprisController.canGoNext
        onClicked: MprisController.next()
    }
}
