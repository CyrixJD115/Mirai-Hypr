import qs.core
import QtQuick
import QtQuick.Shapes

Item {
    id: root

    enum CornerEnum { TopLeft, TopRight, BottomLeft, BottomRight }
    property var corner: RoundCorner.CornerEnum.TopLeft
    property alias leftVisualMargin: shape.anchors.leftMargin
    property alias topVisualMargin: shape.anchors.topMargin
    property alias rightVisualMargin: shape.anchors.rightMargin
    property alias bottomVisualMargin: shape.anchors.bottomMargin

    property int implicitSize: 25
    property color color: "#000000"

    implicitWidth: implicitSize
    implicitHeight: implicitSize

    property bool isTopLeft: corner === RoundCorner.CornerEnum.TopLeft
    property bool isBottomLeft: corner === RoundCorner.CornerEnum.BottomLeft
    property bool isTopRight: corner === RoundCorner.CornerEnum.TopRight
    property bool isBottomRight: corner === RoundCorner.CornerEnum.BottomRight
    property bool isTop: isTopLeft || isTopRight
    property bool isBottom: isBottomLeft || isBottomRight
    property bool isLeft: isTopLeft || isBottomLeft
    property bool isRight: isTopRight || isBottomRight

    Shape { // from a round corner to a cut one: the curve becomes straight
        id: shape
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        readonly property real n: root.implicitSize
        readonly property real bend: 0.5523 * n * Style.between(0, 1)
        // Drawn as the upper left one, and turned over for the others.
        // The item may be larger than the corner, which stands in its own corner of it.
        transform: [
            Scale { origin { x: shape.n / 2; y: shape.n / 2 } xScale: root.isLeft ? 1 : -1; yScale: root.isTop ? 1 : -1 },
            Translate { x: root.isLeft ? 0 : root.width - shape.n; y: root.isTop ? 0 : root.height - shape.n }
        ]
        ShapePath {
            strokeWidth: 0; fillColor: root.color
            startX: 0; startY: 0
            PathLine { x: shape.n; y: 0 }
            PathCubic { x: 0; y: shape.n; control1X: shape.n - shape.bend; control1Y: 0; control2X: 0; control2Y: shape.n - shape.bend }
            PathLine { x: 0; y: 0 }
        }
    }
}
