import QtQuick
import "."

// The hologram frame of the desktop.
Item {
    id: root
    default property alias inside: box.data
    property color tone: Look.accent
    property real pad: 14
    property real open: Look.moves ? 0 : 1
    NumberAnimation on open { running: Look.moves; from: 0; to: 1; duration: 620; easing.type: Easing.OutCubic }
    ShaderEffect {
        anchors.fill: parent; anchors.margins: -14
        property real margin: 14
        property real open: root.open
        property real travel: Math.min(1, root.open * 1.3)
        property real centered: 1
        property real flat_: 0
        property real cut: 13
        property real glow: 0.5 * Look.o.glow
        property real body: 0.86
        property real grid: 0.45
        property real lit: 0.1
        property vector2d size: Qt.vector2d(width, height)
        property real heavy: Look.o.heavy ? 1 : 0
        property real line: Look.o.line
        property color accent: root.tone
        property color inside: Qt.tint(Look.ink, Qt.alpha(root.tone, 0.04))
        fragmentShader: "qrc:/shaders/holo.frag.qsb"
    }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onWheel: e => e.accepted = true } // not through to the globe
    Item { id: box; anchors.fill: parent; anchors.margins: root.pad; opacity: Math.max(0, root.open * 3 - 2) }
}
