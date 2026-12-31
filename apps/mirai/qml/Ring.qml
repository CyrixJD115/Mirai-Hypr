import QtQuick
import QtQuick.Shapes

// How full something is, from 0 to 1.
Item {
    id: root
    property real value: 0
    property bool danger: false
    property real thick: 3.6
    property int parts: 32
    property color tone: danger ? Look.danger : Look.accent
    Behavior on tone { enabled: Look.motion; ColorAnimation { duration: Look.quick } }
    implicitWidth: 116; implicitHeight: width
    Accessible.role: Accessible.ProgressBar
    Loader {
        anchors.fill: parent
        active: Look.effects
        sourceComponent: ShaderEffect {
            property real value: root.value
            property real across: width
            property real thick: root.thick
            property real parts: root.parts
            property real fine: Screen.devicePixelRatio
            property real light: Math.min(1, Look.icon)
            property real split: Look.split
            property color tone: root.tone
            property color line: Look.fade(Look.line, 0.85)
            fragmentShader: "qrc:/qml/ring.frag.qsb"
        }
    }
    Loader { // without a graphics card
        anchors.fill: parent
        active: !Look.effects
        sourceComponent: Shape {
            id: plain
            readonly property real r: width / 2 - root.thick * 2.2
            readonly property real one: 2 * Math.PI * r / root.parts / root.thick
            component Arc: ShapePath {
                id: arc
                property real part: 1
                strokeWidth: root.thick; fillColor: "transparent"; capStyle: ShapePath.FlatCap
                strokeStyle: Look.split > 0.5 ? ShapePath.DashLine : ShapePath.SolidLine; dashPattern: [plain.one * 0.7, plain.one * 0.3]
                PathAngleArc { centerX: plain.width / 2; centerY: plain.width / 2; radiusX: plain.r; radiusY: plain.r; startAngle: -90; sweepAngle: 360 * arc.part }
            }
            Arc { strokeColor: Look.fade(Look.line, 0.85) }
            Arc { strokeColor: root.tone; part: Math.max(0.0001, Math.min(1, root.value)) }
        }
    }
}
