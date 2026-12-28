import QtQuick
import qs.core

// The parent panel reveals once. Its tiles share the frame, without opening
// separate shutters or starting separate clocks for the artwork.
Item {
    id: tile
    property bool selected: false
    property bool highlighted: false
    property color ink: selected ? Qt.tint(Theme.ink, Qt.alpha(accent, 0.12)) : Theme.ink
    property color accent: Theme.neon
    property real radius: 9
    readonly property color edge: selected ? accent : highlighted ? Theme.fg : Theme.steel
    Holo {
        anchors.fill: parent
        visible: Settings.o.hologram
        cut: Math.min(tile.radius, 10); grid: 0; body: 0.98
        tone: tile.edge; ink: tile.ink
        lit: tile.selected ? 1 : tile.highlighted ? 0.84 : 0
        glow: tile.selected ? 0.55 : 0.3
    }
    Rectangle {
        anchors.fill: parent
        visible: !Settings.o.hologram
        radius: tile.radius; color: tile.ink
        border.width: tile.selected || tile.highlighted ? 2 : 1
        border.color: Qt.alpha(tile.edge, tile.selected || tile.highlighted ? 1 : 0.7)
    }
}
