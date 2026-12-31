import QtQuick
import QtQuick.Shapes
import qs.core

// A panel that grows out of the screen's edge: with straight slopes at its ends
// (notch), with round ones (wave), or bowed towards the desktop (arch).
Item {
    id: root
    property string edge: "top"
    property string form: "notch"
    property real slope: 36
    property color fill
    property color tone: Theme.neon
    property bool line: true
    property real glow: 0.5
    property real shown: 1
    readonly property bool tall: edge === "left" || edge === "right"
    readonly property real long: tall ? height : width
    readonly property real deep: tall ? width : height
    readonly property real out: form === "arch" ? 0 : slope // beyond the ends
    readonly property real bow: form === "arch" ? slope : 0
    // How round the slopes are, and how far the arch's ends are straight.
    readonly property real bend: form === "wave" ? 0.5 : 0

    // Drawn as if at the top, then turned to its edge.
    Shape {
        id: shape
        width: root.long; height: root.deep
        x: root.edge === "left" ? 0 : root.edge === "right" ? root.width : root.edge === "bottom" ? root.width : 0
        y: root.edge === "left" ? root.height : root.edge === "bottom" ? root.height : 0
        transformOrigin: Item.TopLeft
        rotation: ({ top: 0, bottom: 180, left: -90, right: 90 })[root.edge]
        preferredRendererType: Shape.CurveRenderer
        readonly property real b: root.long
        readonly property real d: root.deep
        ShapePath {
            fillColor: root.fill
            strokeColor: "transparent"
            startX: -root.out; startY: 0
            PathCubic { x: 0; y: shape.d; control1X: -root.out * (1 - root.bend); control1Y: 0; control2X: -root.out * root.bend; control2Y: shape.d }
            PathCubic { x: shape.b; y: shape.d; control1X: shape.b * 0.3; control1Y: shape.d + root.bow * 4 / 3; control2X: shape.b * 0.7; control2Y: shape.d + root.bow * 4 / 3 }
            PathCubic { x: shape.b + root.out; y: 0; control1X: shape.b + root.out * root.bend; control1Y: shape.d; control2X: shape.b + root.out * (1 - root.bend); control2Y: 0 }
            PathLine { x: -root.out; y: 0 }
        }
        component Rim: ShapePath {
            fillColor: "transparent"
            startX: -root.out; startY: 0
            PathCubic { x: 0; y: shape.d - 0.5; control1X: -root.out * (1 - root.bend); control1Y: 0; control2X: -root.out * root.bend; control2Y: shape.d - 0.5 }
            PathCubic { x: shape.b; y: shape.d - 0.5; control1X: shape.b * 0.3; control1Y: shape.d - 0.5 + root.bow * 4 / 3; control2X: shape.b * 0.7; control2Y: shape.d - 0.5 + root.bow * 4 / 3 }
            PathCubic { x: shape.b + root.out; y: 0; control1X: shape.b + root.out * root.bend; control1Y: shape.d - 0.5; control2X: shape.b + root.out * (1 - root.bend); control2Y: 0 }
        }
        // The same light as on the frames elsewhere: a soft line below a thin one.
        Rim { strokeWidth: root.line ? 5 : 0.01; strokeColor: Qt.alpha(root.tone, root.line ? 0.1 * Math.min(1.5, root.glow * 2) * Style.icon : 0) }
        Rim { strokeWidth: 1; strokeColor: Style.mix(Qt.alpha(Theme.steel, 0.8), Qt.alpha(root.tone, root.line ? 0.55 : 0.2), Style.icon) }
    }
}
