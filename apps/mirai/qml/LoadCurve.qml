import QtQuick
import QtQuick.Shapes

// A curve like that of a fan: points to drag, over what is happening now. A
// click adds one, the right button takes one away, and the arrow keys do the
// fine work. What may be done with a point is decided in den-core; here is
// only what is asked for.
Item {
    id: root
    property var points: []         // [[x, y], …], both from 0 to 100
    property var way: [[0, 100], [100, 100]] // the line through them, with its corners
    property int chosen: 0
    /// A curve that can't be changed: only looked at.
    property bool locked: false
    property int most: 16
    /// The reading, and the reading as the curve sees it; nothing without one.
    property var now: null
    property var names: ["", ""]
    signal edit(var what)
    implicitHeight: 250
    activeFocusOnTab: !locked
    Accessible.role: Accessible.Slider
    Accessible.name: names[1] + " by " + names[0]
    Accessible.description: points[chosen] ? points[chosen][0] + " to " + points[chosen][1] + " %" : ""

    readonly property real west: 44
    readonly property real east: 18
    readonly property real north: 16
    readonly property real south: 30
    readonly property color tone: locked ? Look.dim : Look.accent
    function px(x) { return west + x / 100 * (width - west - east) }
    function py(y) { return north + (1 - y / 100) * (height - north - south) }
    function read(m) { const part = v => Math.max(0, Math.min(100, Math.round(v * 100))); return [part((m.x - west) / (width - west - east)), part(1 - (m.y - north) / (height - north - south))] }
    function level(line, x) {
        for (let i = line.length - 1; i > 0; i--) if (line[i - 1][0] <= x) { const [a, b] = [line[i - 1], line[i]]; return x >= b[0] ? b[1] : a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0]) }
        return line[0][1];
    }

    // ---- another curve: this one bends into it ----

    property var from: way
    property var to: way
    property real t: 1
    readonly property var shown: {
        if (t >= 1) return to;
        const out = [];
        for (let x = 0; x <= 100; x++) { const a = level(from, x); out.push([x, a + (level(to, x) - a) * t]) }
        return out;
    }
    onWayChanged: {
        if (JSON.stringify(way) === JSON.stringify(to)) return;
        const now = shown, held = area.held >= 0;
        bend.stop();
        from = now; to = way;
        if (Look.motion && !held) { t = 0; bend.start() } else t = 1;
    }
    NumberAnimation { id: bend; target: root; property: "t"; to: 1; duration: Look.slow; easing.type: Easing.OutCubic }

    // Each point stays itself while others come and go.
    ListModel { id: marks }
    onPointsChanged: {
        const here = [];
        for (let i = 0; i < marks.count; i++) if (!marks.get(i).gone) here.push(i);
        const n = points.length, by = n - here.length;
        // Where one came in or went, those behind it keep who they are.
        let odd = Math.min(n, here.length);
        if (Math.abs(by) === 1) for (let i = 0; i < odd; i++) if (points[i][0] !== marks.get(here[i]).px || points[i][1] !== marks.get(here[i]).py) odd = i;
        const less = Math.max(0, -by), more = Math.max(0, by);
        for (let k = 0; k < less; k++) marks.setProperty(here[odd + k], "gone", true);
        if (less) here.splice(odd, less);
        for (let k = 0; k < more; k++) {
            const place = odd + k < here.length ? here[odd + k] : marks.count;
            marks.insert(place, { px: points[odd + k][0], py: points[odd + k][1], gone: false });
            for (let i = 0; i < here.length; i++) if (here[i] >= place) here[i]++;
            here.splice(odd + k, 0, place);
        }
        points.forEach((p, i) => { const m = marks.get(here[i]); if (m.px !== p[0]) marks.setProperty(here[i], "px", p[0]); if (m.py !== p[1]) marks.setProperty(here[i], "py", p[1]) });
        order++;
    }
    property int order: 0
    /// Which point a mark is; those that are leaving are none.
    function nth(row) { let n = 0; for (let i = 0; i < row; i++) if (!marks.get(i).gone) n++; return n }
    function sweep(row) { if (row >= 0 && row < marks.count && marks.get(row).gone) marks.remove(row) }

    Repeater {
        model: 5
        Item {
            id: rule
            required property int index
            readonly property int v: index * 25
            readonly property color ink: Look.fade(Look.line, index ? 0.28 : 0.8)
            Rectangle { x: root.px(0); y: Math.round(root.py(rule.v)); width: root.px(100) - x; height: 1; color: rule.ink }
            Rectangle { x: Math.round(root.px(rule.v)); y: root.py(100); width: 1; height: root.py(0) - y; color: rule.ink }
            Words { mono: true; x: root.west - 9 - width; y: root.py(rule.v) - height / 2; text: rule.v; color: Look.dim; font.pixelSize: 10 }
            Words { mono: true; visible: rule.index > 0 && rule.index < 4; x: root.px(rule.v) - width / 2; y: root.py(0) + 7; text: rule.v; color: Look.dim; font.pixelSize: 10 }
        }
    }
    Words { x: root.px(100) - width; y: root.py(0) + 7; text: root.names[0]; color: Look.dim; font.pixelSize: 10 }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        readonly property var line: root.shown.map(p => Qt.point(root.px(p[0]), root.py(p[1])))
        id: drawn
        ShapePath {
            strokeWidth: -1; fillColor: Look.fade(root.tone, 0.07)
            PathPolyline { path: [Qt.point(root.px(0), root.py(0)), ...drawn.line, Qt.point(root.px(100), root.py(0)), Qt.point(root.px(0), root.py(0))] }
        }
        component Line: ShapePath { fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathPolyline { path: drawn.line } }
        Line { strokeWidth: 7; strokeColor: Look.fade(root.tone, 0.13) }
        Line { strokeWidth: 2; strokeColor: root.tone }
    }
    Words { x: root.px(0) + 8; y: root.py(100) + 4; text: root.names[1]; color: Look.dim; font.pixelSize: 10 }

    // ---- the reading itself is a thin mark, the light is what counts ----

    Sight { id: sight }
    Item {
        id: reading
        property real load: 0
        property real seen: 0
        property bool first: true
        readonly property var now: root.now
        onNowChanged: if (now) { load = now[0]; seen = now[1]; first = false }
        component Glide: Behavior { enabled: Look.motion && !reading.first && reading.opacity > 0 && sight.seen; NumberAnimation { duration: Look.slow; easing.type: Easing.InOutSine } }
        Glide on load {}
        Glide on seen {}
        anchors.fill: parent
        opacity: now ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Look.slow } }
        readonly property real x_: root.px(Math.max(0, Math.min(100, seen)))
        readonly property real y_: root.py(root.level(root.shown, Math.max(0, Math.min(100, seen))))
        Column { // dashes, without a shape that would be made again each time
            x: Math.round(root.px(Math.max(0, Math.min(100, reading.load)))); y: root.py(100)
            spacing: 5
            Repeater { model: Math.ceil((root.py(0) - root.py(100)) / 8); Rectangle { width: 1; height: 3; color: Look.fade(Look.second, 0.75) } }
        }
        Rectangle { x: reading.x_; y: reading.y_; width: 1; height: Math.max(0, root.py(0) - y); color: Look.fade(Look.fg, 0.35) }
        Rectangle { objectName: "light"; x: reading.x_ - 11; y: reading.y_ - 11; width: 22; height: 22; radius: 11; color: Look.fade(Look.second, 0.22); Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: Look.second } }
    }

    // ---- the points ----

    MouseArea {
        id: area
        property int held: -1
        property int near: -1
        anchors.fill: parent
        enabled: !root.locked
        hoverEnabled: true; preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: root.locked ? Qt.ArrowCursor : held >= 0 ? Qt.ClosedHandCursor : near >= 0 ? Qt.OpenHandCursor : free ? Qt.CrossCursor : Qt.ArrowCursor
        readonly property bool free: containsMouse && inside(mouseX, mouseY) && root.points.length < root.most
        function inside(x, y) { return x >= root.west - 6 && y <= root.height - root.south + 6 }
        function under(m) {
            let best = -1, least = 16;
            root.points.forEach((p, i) => { const d = Math.hypot(root.px(p[0]) - m.x, root.py(p[1]) - m.y); if (d <= least) { least = d; best = i } });
            return best;
        }
        onPressed: m => {
            root.forceActiveFocus(Qt.MouseFocusReason);
            const i = under(m);
            if (m.button === Qt.RightButton) {
                held = -1; near = -1;
                if (i >= 0 && root.points.length > 1) root.edit({ remove: i });
                return;
            }
            if (i >= 0) { held = i; root.edit({ choose: i }); return }
            const at = root.read(m);
            if (!inside(m.x, m.y) || root.points.length >= root.most || root.points.some(p => p[0] === at[0])) return;
            // It can be dragged on at once.
            held = root.points.filter(p => p[0] < at[0]).length;
            root.edit({ add: at });
        }
        onPositionChanged: m => {
            if (held < 0) { near = under(m); return }
            if (pressed && held < root.points.length) root.edit({ move: [held, root.read(m)] });
        }
        onReleased: m => { held = -1; near = under(m) }
        onCanceled: { held = -1; near = -1 }
        onExited: near = -1
    }
    Keys.onPressed: e => {
        const p = points[chosen], by = e.modifiers & Qt.ShiftModifier ? 5 : 1;
        if (locked || !p) return;
        const to = { [Qt.Key_Left]: [-by, 0], [Qt.Key_Right]: [by, 0], [Qt.Key_Up]: [0, by], [Qt.Key_Down]: [0, -by] }[e.key];
        // With Ctrl another point is meant.
        if (to && e.modifiers & Qt.ControlModifier) edit({ choose: Math.max(0, Math.min(points.length - 1, chosen + Math.sign(to[0]))) });
        else if (to) edit({ move: [chosen, [p[0] + to[0], p[1] + to[1]]] });
        else if (e.key === Qt.Key_Delete && points.length > 1) edit({ remove: chosen });
        else return;
        e.accepted = true;
    }
    Repeater {
        model: marks
        Item {
            id: mark
            required property int index
            required property real px
            required property real py
            required property bool gone
            readonly property int n: { root.order; return root.nth(index) }
            objectName: gone ? "" : "point " + n
            readonly property bool on: n === root.chosen && !gone && !root.locked
            readonly property bool near: !gone && (area.held >= 0 ? area.held : area.near) === n
            property real vx: px
            property real vy: py
            component Go: Behavior { enabled: Look.motion && area.held < 0; NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } }
            Go on vx {}
            Go on vy {}
            x: root.px(vx); y: root.py(vy)
            property bool here: false
            Component.onCompleted: here = true
            scale: here && !gone && !root.locked ? 1 : 0; visible: scale > 0
            Behavior on scale { enabled: Look.motion; NumberAnimation { duration: Look.quick * 1.5; easing.type: Easing.OutCubic } }
            onScaleChanged: if (gone && scale === 0) Qt.callLater(root.sweep, index)
            Rectangle { anchors.centerIn: parent; width: 26; height: 26; radius: 13; color: Look.fade(Look.accent, 0.16); border { width: root.activeFocus ? 1.5 : 0; color: Look.accent } opacity: mark.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Look.quick } } }
            Rectangle {
                property real r: mark.near ? 7.5 : 5.5
                Behavior on r { enabled: Look.motion; Lively {} }
                anchors.centerIn: parent
                width: r * 2; height: r * 2; radius: r
                color: mark.on ? Look.accent : Look.mix(Look.bg, Look.accent, 0.25)
                border { width: 1.6; color: mark.on ? Look.fg : Look.accent }
            }
        }
    }
    Words { // what the point under the hand says
        id: tip
        readonly property var p: root.points[area.held >= 0 ? area.held : area.near] ?? null
        property var last: p
        onPChanged: if (p) last = p
        readonly property real cx: last ? root.px(last[0]) : 0
        readonly property real cy: last ? root.py(last[1]) : 0
        mono: true; font.pixelSize: 12
        text: last ? last[0] + " \u2192 " + last[1] + " %" : ""
        x: cx < root.width - 90 ? cx + 12 : cx - 12 - width
        y: (cy > root.north + 30 ? cy - 18 : cy + 20) - height / 2
        opacity: p && !root.locked ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Look.quick } }
    }
}
