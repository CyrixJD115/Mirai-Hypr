import QtQuick
import QtQuick.Shapes

// The curve of an animation. A bezier has two handles to drag, or to move with
// the arrow keys; a spring only shows how it swings. Another curve is not put
// in its place: this one bends into it.
Item {
    id: root
    property var way: [0, 1]        // the curve in equal steps
    property var bezier: null       // its handles, x and y of each
    property real low: -0.35
    property real high: 1.55
    /// Where the light on it is, and how bright.
    property real at: 0
    property real light: 0
    signal handle(int i, real x, real y)
    implicitHeight: 210

    function px(x) { return 14 + x * (width - 28) }
    function py(y) { return height * (1 - (y - low) / (high - low)) }
    function read(x) { const n = shown.length - 1, i = Math.max(0, Math.min(n - 1, Math.floor(x * n))); return shown[i] + (shown[i + 1] - shown[i]) * (x * n - i) }

    property var from: way
    property var to: way
    property real t: 1
    readonly property var shown: t >= 1 || from.length !== to.length ? to : to.map((v, i) => from[i] + (v - from[i]) * t)
    onWayChanged: {
        const now = shown;
        // What a hand moves follows it at once.
        const far = area.held >= 0 || now.length !== way.length ? 0 : way.reduce((most, v, i) => Math.max(most, Math.abs(v - now[i])), 0);
        bend.stop();
        from = now; to = way;
        if (Look.motion && far > 0.12) { t = 0; bend.start() } else t = 1;
    }
    NumberAnimation { id: bend; target: root; property: "t"; to: 1; duration: Look.slow; easing.type: Easing.OutCubic }

    Repeater { model: 2; Rectangle { required property int index; x: 14; width: root.width - 28; height: 1; y: Math.round(root.py(index)); color: Look.fade(Look.line, 0.6) } }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        component Line: ShapePath { fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathPolyline { path: root.shown.map((v, i) => Qt.point(root.px(i / (root.shown.length - 1)), root.py(v))) } }
        Line { strokeWidth: 7; strokeColor: Look.fade(Look.accent, 0.14) }
        Line { strokeWidth: 2.2; strokeColor: Look.accent }
    }
    Repeater { // the way to each handle
        model: 2
        Rectangle {
            required property int index
            readonly property Item knob: knobs.itemAt(index)
            readonly property real dx: (knob?.cx ?? 0) - root.px(index)
            readonly property real dy: (knob?.cy ?? 0) - root.py(index)
            x: root.px(index); y: root.py(index) - height / 2; width: Math.hypot(dx, dy); height: 1.2
            transformOrigin: Item.Left; rotation: Math.atan2(dy, dx) * 180 / Math.PI
            antialiasing: true; opacity: knob?.opacity ?? 0; color: Look.fade(Look.second, 0.8)
        }
    }
    MouseArea {
        id: area
        property int held: -1
        anchors.fill: parent
        enabled: !!root.bezier
        preventStealing: true
        cursorShape: enabled ? held >= 0 ? Qt.ClosedHandCursor : Qt.OpenHandCursor : Qt.ArrowCursor
        function go(m) { root.handle(held, (m.x - 14) / (root.width - 28), root.low + (1 - m.y / root.height) * (root.high - root.low)) }
        onPressed: m => {
            const far = i => { const k = knobs.itemAt(i); return Math.hypot(k.cx - m.x, k.cy - m.y) };
            const i = far(0) < far(1) ? 0 : 1;
            // Beside it a finger scrolls the page.
            if (far(i) >= 60) { m.accepted = false; return }
            held = i;
            knobs.itemAt(i).forceActiveFocus(Qt.MouseFocusReason);
            go(m);
        }
        onPositionChanged: m => { if (held >= 0) go(m) }
        onReleased: held = -1
        onCanceled: held = -1
    }
    Rectangle { // the light
        x: root.px(root.at) - 9; y: root.py(root.read(root.at)) - 9; width: 18; height: 18; radius: 9
        visible: opacity > 0; opacity: root.light
        color: Look.fade(Look.accent, 0.25)
        Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: Look.fg }
    }
    Repeater {
        id: knobs
        model: 2
        Item {
            id: knob
            required property int index
            objectName: "handle " + index
            property real hx: index ? 1 : 0
            property real hy: index ? 1 : 0
            readonly property var mine: root.bezier
            onMineChanged: if (mine) { hx = mine[index * 2]; hy = mine[index * 2 + 1] }
            component Go: Behavior { enabled: Look.motion && area.held < 0; NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } }
            Go on hx {}
            Go on hy {}
            readonly property real cx: root.px(hx)
            readonly property real cy: root.py(hy)
            x: cx; y: cy
            opacity: root.bezier ? 1 : 0; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Look.slow } }
            activeFocusOnTab: !!root.bezier
            Accessible.role: Accessible.Slider
            Accessible.name: (index ? "Second" : "First") + " handle, " + (mine ? mine[index * 2] + " and " + mine[index * 2 + 1] : "")
            Keys.onPressed: e => {
                const by = e.modifiers & Qt.ShiftModifier ? 0.05 : 0.01, to = { [Qt.Key_Left]: [-by, 0], [Qt.Key_Right]: [by, 0], [Qt.Key_Up]: [0, by], [Qt.Key_Down]: [0, -by] }[e.key];
                if (!to || !mine) return;
                root.handle(index, mine[index * 2] + to[0], mine[index * 2 + 1] + to[1]);
                e.accepted = true;
            }
            Rectangle {
                property real r: area.held === knob.index ? 9 : 7
                anchors.centerIn: parent
                width: r * 2; height: r * 2; radius: r
                Behavior on r { enabled: Look.motion; Lively {} }
                color: Look.second
                border { width: 2; color: Look.fg }
            }
            Rectangle { anchors.centerIn: parent; width: 26; height: 26; radius: 13; color: "transparent"; border { width: 1.5; color: Look.accent } opacity: knob.activeFocus ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Look.quick } } }
        }
    }
}
