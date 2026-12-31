import QtQuick
import QtQuick.Shapes
import ".."

// A panel of the small desktop, at its place between modern and futuristic. A
// corner is an arc or a cut, whichever takes more of it.
Item {
    id: root
    property var st: ({})
    property color accent
    property color ground
    property color steel
    property real solid: 0.9
    property real most: 99          // of a corner that is cut
    readonly property real r: Math.max(0.01, Math.min((st.radius ?? 2.5) * 0.7, height / 2))
    readonly property real k: Math.min((st.cut ?? 14) * 0.8, most, height * 0.35)
    readonly property bool sharp: k > r * 0.6
    readonly property real e: sharp ? k : r
    component Edge: ShapePath {
        fillColor: "transparent"
        startX: root.r; startY: 0
        PathLine { x: root.width - root.e; y: 0 }
        PathArc { x: root.width; y: root.e; radiusX: root.sharp ? 1e4 : root.r; radiusY: root.sharp ? 1e4 : root.r }
        PathLine { x: root.width; y: root.height - root.r }
        PathArc { x: root.width - root.r; y: root.height; radiusX: root.r; radiusY: root.r }
        PathLine { x: root.e; y: root.height }
        PathArc { x: 0; y: root.height - root.e; radiusX: root.sharp ? 1e4 : root.r; radiusY: root.sharp ? 1e4 : root.r }
        PathLine { x: 0; y: root.r }
        PathArc { x: root.r; y: 0; radiusX: root.r; radiusY: root.r }
    }
    Rectangle { anchors { fill: parent; margins: -2; topMargin: 2; bottomMargin: -5 } radius: root.r + 3; color: "#000000"; opacity: 0.28 * (root.st.shadow ?? 0) }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        Edge { strokeColor: Look.fade(root.accent, 0.13 * Math.min(1.5, root.st.glow ?? 1)); strokeWidth: 6 }
        Edge {
            strokeWidth: 1
            strokeColor: Look.mix(Look.fade(root.steel, 0.7), Look.fade(root.accent, 0.75), Math.min(1, root.st.line ?? 1))
            fillGradient: LinearGradient {
                y2: root.height
                GradientStop { position: 0; color: Look.fade(Look.mix(root.ground, root.steel, 0.3 * (root.st.shade ?? 0)), root.solid) }
                GradientStop { position: 1; color: Look.fade(root.ground, root.solid) }
            }
        }
    }
    Shape { // the fine grid
        anchors { fill: parent; margins: 6 }
        visible: opacity > 0 && root.height > 50
        opacity: 0.5 * (root.st.grid ?? 1)
        ShapePath {
            strokeWidth: 1; strokeColor: Look.fade(root.accent, 0.5); fillColor: "transparent"
            strokeStyle: ShapePath.DashLine; dashPattern: [1, 11]; capStyle: ShapePath.FlatCap
            PathMultiline { paths: { const all = []; for (let y = 6; y < root.height - 12; y += 12) all.push([Qt.point(6, y), Qt.point(root.width - 12, y)]); return all } }
        }
    }
}
