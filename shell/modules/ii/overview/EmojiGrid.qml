pragma ComponentBehavior: Bound
import QtQuick
import qs.core
import qs.island
import qs.parts
import qs.services
import Quickshell

Column {
    id: root
    readonly property int columns: Math.max(1, Math.floor(width / 48))
    readonly property var entries: Emojis.fuzzyQuery(IslandState.query.slice(IslandState.prefix.emojis.length))
    function copy() {
        const entry = entries[grid.currentIndex]
        if (entry) {
            Quickshell.clipboardText = entry.split(" ")[0]
            IslandState.close()
        }
    }
    function move(key) {
        const page = columns * Math.max(1, Math.floor(grid.height / grid.cellHeight))
        const delta = key === Qt.Key_PageUp ? -page : key === Qt.Key_PageDown ? page
            : key === Qt.Key_Up ? -columns : key === Qt.Key_Down ? columns : key === Qt.Key_Left ? -1 : 1
        grid.currentIndex = Math.max(0, Math.min(entries.length - 1, grid.currentIndex + delta))
    }
    GridView {
        id: grid
        width: parent.width
        height: root.height - 28
        clip: true
        cellWidth: Math.floor(width / root.columns)
        cellHeight: 48
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: Theme.fast
        model: root.entries
        onModelChanged: currentIndex = 0
        onCountChanged: if (count && currentIndex < 0) currentIndex = 0
        delegate: Rectangle {
            id: tile
            required property string modelData
            required property int index
            width: grid.cellWidth - 3; height: grid.cellHeight - 3
            radius: Settings.o.hologram ? 4 : 12
            color: Qt.alpha(Theme.neon, GridView.isCurrentItem ? 0.2 : 0)
            Text { anchors.centerIn: parent; text: tile.modelData.split(" ")[0]; font.family: "Noto Color Emoji"; font.pixelSize: 24 }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: grid.currentIndex = tile.index
                onClicked: { grid.currentIndex = tile.index; root.copy() }
            }
        }
    }
    Label {
        width: parent.width; height: 28
        horizontalAlignment: Text.AlignHCenter
        text: grid.currentItem ? grid.currentItem.modelData.split(" ").slice(1).join(" ") + "    ↵ Copy" : "No matching emoji"
    }
}
