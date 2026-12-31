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

    // Its corners, in proportion to a large panel's.
    readonly property real cut: (small ? 9 : 16) * Look.cut / 14
    readonly property real radius: (small ? 12 : 22) * Look.radius / 24
    readonly property color inside: Look.mix(Look.mix(ground, tone, 0.035), Look.mix(ground, Look.line, 0.12), Look.soft)

    Loader {
        anchors { fill: parent; margins: -14 }
        active: root.there && Look.effects && !(root.bare && root.a >= 1)
        // Many thin lines at once would be a flash.
        opacity: root.style === "fade" ? root.near : root.bare && root.height < 40 ? 0.35 : 1
        sourceComponent: ShaderEffect {
            property real margin: 14
            property real open: root.style === "fade" ? 1 : root.a
            property real travel: root.travel
            property real centered: root.centered ? 1 : 0
            property real flat_: root.style === "scan" ? 1 : 0
            property real cut: Math.min(root.cut, root.height * 0.35)
            property real radius: root.radius
            property real glow: (root.small ? 0.3 : 0.5) * Look.glow
            property real body: root.bare ? 0 : root.solid
            property real grid: !root.bare && root.height >= 64 ? 0.6 * Look.grid : 0
            property real lit: root.lit
            property vector2d size: Qt.vector2d(width, height)
            property real heavy: Look.heavy ? 1 : 0
            property real ticks: Look.ticks ? 1 : 0
            property real line: root.bare ? Look.beam * (1 - root.travel) : Look.beam
            property real shade: root.bare ? 0 : Look.soft
            property real shadow: root.bare ? 0 : Look.shadow
            property color accent: root.tone
            property color steel: Look.fade(Look.line, root.bare ? 0 : 0.7)
            property color inside: root.inside
            fragmentShader: "qrc:/art/holo.frag.qsb"
        }
    }
    Loader { // the same shape, without a graphics card
        anchors.fill: parent
        active: root.there && !Look.effects && !root.bare
        opacity: root.near
        sourceComponent: Shape {
            id: plain
            readonly property real round: Look.ticks ? 0.01 : Math.max(0.01, Math.min(root.radius, width / 2, height / 2))
            readonly property real cut: Look.ticks ? 0 : Math.min(root.cut * (Look.heavy ? 1 : 0.6), height * 0.35)
            // What takes more of a corner: the cut, or the rounding.
            readonly property bool sharp: cut > round * 0.586
            readonly property real other: sharp ? cut : round
            component Corner: PathArc { property bool straight: false; radiusX: straight ? 1e5 : plain.round; radiusY: radiusX }
            ShapePath {
                strokeWidth: 1
                strokeColor: Look.mix(Look.fade(Look.line, 0.7), Look.fade(root.tone, 0.3 + 0.4 * root.lit), Math.min(1, Math.max(Look.beam, root.lit)))
                fillGradient: LinearGradient {
                    y2: plain.height
                    GradientStop { position: 0; color: Look.fade(Qt.lighter(root.inside, 1 + 0.4 * Look.soft), root.solid) }
                    GradientStop { position: 1; color: Look.fade(root.inside, root.solid) }
                }
                startX: plain.round; startY: 0.5
                PathLine { x: plain.width - plain.other; y: 0.5 }
                Corner { x: plain.width - 0.5; y: plain.other; straight: plain.sharp }
                PathLine { x: plain.width - 0.5; y: plain.height - plain.round }
                Corner { x: plain.width - plain.round; y: plain.height - 0.5 }
                PathLine { x: plain.other; y: plain.height - 0.5 }
                Corner { x: 0.5; y: plain.height - plain.other; straight: plain.sharp }
                PathLine { x: 0.5; y: plain.round }
                Corner { x: plain.round; y: 0.5 }
            }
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
            x: -shutter.x + (root.style === "fade" ? Look.soft * Math.pow(1 - root.a, 3) * 34 : 0)
            width: root.width; height: root.height
        }
    }
}
