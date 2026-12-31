import QtQuick
import QtQuick.Shapes

// The theme's emblem in its orbit, lit by the shell's own icon effect.
Item {
    id: root
    readonly property real core: width / 2
    /// Another theme's, where it is not the active one.
    property url logo: Look.o.logo ? "file://" + Look.o.logo : "qrc:/art/mirai.svg"
    property color tone: Look.accent
    component Orbit: ShapePath {
        id: orbit
        property real r: root.core
        fillColor: "transparent"
        capStyle: ShapePath.FlatCap
        PathAngleArc { centerX: root.core; centerY: root.core; radiusX: orbit.r; radiusY: orbit.r; startAngle: -90; sweepAngle: 360 }
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        Orbit { strokeWidth: 1; strokeColor: Look.fade(Look.line, 0.8) }
        Orbit { r: root.core * 1.18; strokeWidth: 1.4; strokeColor: Look.fade(root.tone, 0.5 * Look.icon); strokeStyle: ShapePath.DashLine; dashPattern: [2.2, 1.6] }
        Orbit { r: root.core * 1.62; strokeWidth: 1; strokeColor: Look.fade(Look.line, 0.7 * Look.icon); strokeStyle: ShapePath.DashLine; dashPattern: [1, 4.4] }
    }
    Image {
        id: art
        anchors.centerIn: parent
        width: root.core * 1.36; height: width
        source: root.logo
        sourceSize: Qt.size(192, 192)
        fillMode: Image.PreserveAspectFit
        mipmap: true
        visible: !light.active
    }
    Loader {
        id: light
        anchors { fill: art; margins: -4 }
        active: Look.icon > 0 && Look.effects && art.status === Image.Ready
        sourceComponent: ShaderEffect {
            property var artwork: art
            property vector2d size: Qt.vector2d(width, height)
            property vector2d face: Qt.vector2d(Math.max(1, art.paintedWidth), Math.max(1, art.paintedHeight))
            property color accent: root.tone
            property color second: Look.second
            property color tint: Look.second
            property real mono: 0
            property real circle: 0
            property real amount: Look.icon
            property real line: Look.o.ownLine ?? 1
            property real glow: Look.o.ownGlow ?? 1
            property real grid: Math.min(1, Look.grid)
            property real rim: Look.heavy ? 1.35 : 1
            property real lit: 0
            fragmentShader: "qrc:/art/icon.frag.qsb"
        }
    }
}
