import QtQuick
import QtQuick.Shapes

// The last minute of something from 0 to 1, newest last. A new reading comes in
// from the right while `slide` goes from 0 to 1; nothing where nobody looked.
Item {
    id: root
    property var past: []
    property int room: 32
    /// How many readings the newest is ahead of what was drawn before.
    property int steps: 1
    property real slide: 1
    property color tone: Look.accent
    readonly property real gap: width / (room - 2)
    clip: true
    // Only a new reading changes the shape. Between two of them it is moved.
    readonly property var paths: {
        const h = height, g = gap, n = past.length, y = v => (h - 2 - Math.max(0, Math.min(1, v)) * (h - 6)).toFixed(2), x = i => (width - (n - 1 - i) * g).toFixed(2);
        let line = "", area = "", from = -1;
        const end = i => { if (from >= 0 && i - 1 > from) area += ` L ${x(i - 1)} ${h} L ${x(from)} ${h} Z`; from = -1 };
        for (let i = 0; i < n; i++) {
            const v = past[i];
            if (v === null) { end(i); continue }
            if (from < 0) {
                from = i;
                if (i + 1 < n && past[i + 1] !== null) { line += ` M ${x(i)} ${y(v)}`; area += ` M ${x(i)} ${y(v)}` }
                continue;
            }
            const c = ` C ${x(i - 0.5)} ${y(past[i - 1])} ${x(i - 0.5)} ${y(v)} ${x(i)} ${y(v)}`;
            line += c; area += c;
        }
        end(n);
        return { line: line || "M 0 0", area: area || "M 0 0" };
    }
    Repeater {
        model: 3
        Rectangle { required property int index; y: Math.round(root.height * (index + 1) / 4); width: root.width; height: 1; color: Look.fade(Look.line, 0.18) }
    }
    Shape {
        width: parent.width; height: parent.height
        x: (1 - root.slide) * root.gap * root.steps
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillGradient: LinearGradient { y1: 0; y2: root.height; GradientStop { position: 0; color: Look.fade(root.tone, 0.34) } GradientStop { position: 1; color: Look.fade(root.tone, 0) } }
            PathSvg { path: root.paths.area }
        }
        component Line: ShapePath { fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathSvg { path: root.paths.line } }
        Line { strokeWidth: 5; strokeColor: Look.fade(root.tone, 0.14) }
        Line { strokeWidth: 1.6; strokeColor: root.tone }
    }
}
