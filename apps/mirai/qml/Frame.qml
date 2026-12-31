import QtQuick
import QtQuick.Shapes

// A panel with the shell's own holographic frame. `a` opens it: the line, the
// frame and what is inside follow the same edge as in shell/parts/Holo.qml.
Item {
    id: root
    default property alias content: body.data
    property real a: 1
    property bool small: false
    property real lit: 0
    property color tone: Look.accent
    property real solid: 0.8
    property color ground: Look.bg  // another theme's, on its card
    property bool bare: false       // only the opening, without a frame at rest
    readonly property string style: Look.reveal
    readonly property bool centered: style !== "scan" && style !== "sweep"
    readonly property real travel: style === "fade" ? 1 : centered ? 1 - Math.pow(1 - Look.ramp(0.42, 1, a), 2.2) : Look.ramp(0.15, 1, a)
    readonly property real near: style === "fade" ? Look.ramp(0, 1, a) : centered ? Look.ramp(0.46, 0.78, a) : Look.ramp(0.16, 0.45, a)
    readonly property bool there: a > 0.001 && width > 2 && height > 2
    Behavior on lit { enabled: Look.motion; Lively {} }

    Loader {
        anchors { fill: parent; margins: -14 }
        active: root.there && Look.hologram && Look.effects && !(root.bare && root.a >= 1)
        // Many thin lines at once would be a flash.
        opacity: root.style === "fade" ? root.near : root.bare && root.height < 40 ? 0.35 : 1
        sourceComponent: ShaderEffect {
            property real margin: 14
            property real open: root.style === "fade" ? 1 : root.a
            property real travel: root.travel
            property real centered: root.centered ? 1 : 0
            property real flat_: root.style === "scan" ? 1 : 0
            property real cut: Math.min(root.small ? 9 : 16, root.height * 0.35)
            property real glow: (root.small ? 0.3 : 0.5) * (Look.o.glow ?? 1)
            property real body: root.bare ? 0 : root.solid
            property real grid: Look.o.grid && !root.bare && root.height >= 64 ? 0.6 : 0
            property real lit: root.lit
            property vector2d size: Qt.vector2d(width, height)
            property real heavy: Look.o.heavy ? 1 : 0
            property real line: root.bare ? (Look.o.line ?? 1) * (1 - root.travel) : Look.o.line ?? 1
            property color accent: root.tone
            property color inside: Look.mix(root.ground, root.tone, 0.035)
            fragmentShader: "qrc:/art/holo.frag.qsb"
        }
    }
    Loader { // the same shape, without a graphics card
        anchors.fill: parent
        active: root.there && Look.hologram && !Look.effects && !root.bare
        opacity: root.near
        sourceComponent: Shape {
            id: plain
            readonly property real cut: Math.min((root.small ? 9 : 16) * (Look.o.heavy ? 1 : 0.6), height * 0.35)
            ShapePath {
                strokeWidth: 1
                strokeColor: Look.fade(root.tone, (0.3 + 0.4 * root.lit) * (Look.o.line ?? 1))
                fillColor: Look.fade(Look.mix(root.ground, root.tone, 0.035), root.solid)
                startX: 0.5; startY: 0.5
                PathLine { x: plain.width - plain.cut; y: 0.5 }
                PathLine { x: plain.width - 0.5; y: plain.cut }
                PathLine { x: plain.width - 0.5; y: plain.height - 0.5 }
                PathLine { x: plain.cut; y: plain.height - 0.5 }
                PathLine { x: 0.5; y: plain.height - plain.cut }
                PathLine { x: 0.5; y: 0.5 }
            }
        }
    }
    Rectangle { // the soft look
        anchors.fill: parent
        visible: !Look.hologram && !root.bare && root.there
        opacity: root.near
        radius: Math.min(root.small ? 12 : 22, height / 2)
        border { width: 1; color: Look.mix(Look.fade(Look.line, 0.55), root.tone, root.lit * 0.6) }
        gradient: Gradient {
            GradientStop { position: 0; color: Look.fade(Look.mix(root.ground, Look.line, 0.26), 0.82) }
            GradientStop { position: 1; color: Look.fade(root.ground, 0.82) }
        }
    }
    Item {
        id: shutter
        clip: root.travel < 1
        opacity: root.near
        width: root.width * (root.style === "scan" ? 1 : root.travel)
        height: root.height * (root.style === "scan" ? root.travel : 1)
        x: root.centered ? (root.width - width) / 2 : 0
        Item {
            id: body
            // Softly, it slides in instead.
            x: -shutter.x + (Look.hologram ? 0 : Math.pow(1 - root.a, 3) * 34)
            width: root.width; height: root.height
        }
    }
}
