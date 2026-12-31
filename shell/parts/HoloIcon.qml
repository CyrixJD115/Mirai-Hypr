import QtQuick
import qs.core

// Use the original image as a texture. No layer capture, timer or second reveal.
// The surrounding Holo/Reveal owns motion and clipping.
Item {
    id: root
    property alias source: art.source
    property alias sourceSize: art.sourceSize
    property alias asynchronous: art.asynchronous
    property alias mipmap: art.mipmap
    property real implicitSize: 32
    property color accent: Theme.neon
    property color second: Theme.peri
    property real lit: 0
    property bool project: true
    property bool monochrome: false
    property bool circular: false
    property color tint: second
    implicitWidth: implicitSize
    implicitHeight: implicitSize

    Image {
        id: art
        anchors.fill: parent
        sourceSize: Qt.size(2 * root.implicitSize, 2 * root.implicitSize)
        fillMode: Image.PreserveAspectFit
        mipmap: true
        visible: !light.visible
    }
    ShaderEffect {
        id: light
        anchors.fill: parent
        anchors.margins: -4
        readonly property bool holographic: root.project && Style.icon > 0
        visible: (holographic || root.monochrome || root.circular) && art.status === Image.Ready
            && root.width > 0 && root.height > 0 && GraphicsInfo.api !== GraphicsInfo.Software
        property var artwork: art
        property vector2d size: Qt.vector2d(width, height)
        property vector2d face: Qt.vector2d(Math.max(1, art.paintedWidth), Math.max(1, art.paintedHeight))
        property color accent: root.accent
        property color second: root.second
        property color tint: root.tint
        property real mono: root.monochrome ? 1 : 0
        property real circle: root.circular ? 1 : 0
        property real line: holographic ? Settings.o.holoLine : 0
        property real glow: Settings.o.holoGlow * (Motion.plain ? 0.6 : 1)
        property real grid: Settings.o.holoDots && !Motion.plain ? 1 : 0
        property real amount: Style.icon
        property real rim: Style.heavy ? 1.35 : 1
        property real lit: root.lit
        fragmentShader: Qt.resolvedUrl("../shaders/icon.frag.qsb")
    }
}
