import QtQuick
import QtQuick.Shapes
import qs.core

// A ring for what changes all the time. Each step of it draws the whole panel
// anew, so it takes few of them.
Item {
    id: root
    property real value: 0
    property real thickness: 2
    property color tone: Theme.neon
    property color track: Qt.alpha(tone, 0.2)
    property real shown: 0
    property real from: 0
    Component.onCompleted: shown = value
    onValueChanged: {
        run.stop();
        from = shown;
        if (Theme.fast > 0 && visible) run.start(); else shown = value;
    }
    FrameClock {
        id: run
        fps: 25; durationMs: Theme.fast
        onFrame: (seconds, elapsed) => {
            const at = Math.min(1, elapsed / durationMs);
            root.shown = root.from + (root.value - root.from) * (1 - (1 - at) * (1 - at));
            if (at >= 1) stop();
        }
    }
    component Arc: ShapePath {
        id: arc
        property real sweep: 360
        fillColor: "transparent"; strokeWidth: root.thickness; capStyle: ShapePath.RoundCap
        PathAngleArc { centerX: root.width / 2; centerY: root.height / 2; radiusX: root.width / 2 - root.thickness; radiusY: radiusX; startAngle: -90; sweepAngle: arc.sweep }
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        Arc { strokeColor: root.track }
        Arc { strokeColor: root.shown > 0.005 ? root.tone : "transparent"; sweep: 360 * Math.max(0.001, Math.min(1, root.shown)) }
    }
}
