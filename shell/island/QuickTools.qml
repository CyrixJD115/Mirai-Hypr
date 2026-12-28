pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.core
import qs.services
import qs.modules.common.utils

// The same two actions in both toolbars. Only the settings buttons change pages.
RowLayout {
    id: root
    property bool expanded: false
    property bool labels: false
    spacing: expanded ? 2 : 5

    IslandButton {
        Layout.fillWidth: root.expanded
        symbol: "image_search"
        text: root.labels ? "Image search" : ""
        hint: ScreenshotAction.provider === "unsupported" ? "Choose an image provider"
            : "Select an area to search with " + ScreenshotAction.providerName
        onClicked: {
            if (ScreenshotAction.provider === "unsupported") IslandState.select("lens")
            else IslandState.capture("")
        }
    }
    IslandButton {
        visible: root.expanded
        implicitWidth: 32
        symbol: "tune"
        hint: "Image search settings"
        selected: IslandState.tab === "lens"
        onClicked: IslandState.select(selected ? "home" : "lens")
    }
    IslandButton {
        Layout.fillWidth: root.expanded
        Layout.leftMargin: root.expanded ? 5 : 0
        symbol: SongRec.running ? "stop" : "graphic_eq"
        text: root.labels ? (SongRec.running ? "Stop ID" : "Music ID") : ""
        selected: SongRec.running
        tone: SongRec.running ? Theme.rose : Theme.neon
        hint: SongRec.running ? "Stop listening · " + SongRec.sourceName
            : !SongRec.ready ? "Configure music recognition"
            : "Identify music · " + SongRec.sourceName + " · " + SongRec.providerName
        onClicked: {
            if (SongRec.running || SongRec.ready) SongRec.toggleRunning()
            else IslandState.select("music")
        }
    }
    IslandButton {
        visible: root.expanded
        implicitWidth: 32
        symbol: "tune"
        hint: "Music ID settings"
        selected: IslandState.tab === "music"
        onClicked: IslandState.select(selected ? "home" : "music")
    }
}
