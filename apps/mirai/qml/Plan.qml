import QtQuick
import Rt

// The user's screens, small, with their panels and parts. Places and thickness
// are to scale, though never too thin to see or to press; how long a part is only
// the shell knows, so that is a guess.
Item {
    id: root
    property var win
    readonly property var o: Rt.state.panels
    readonly property var all: o.all ?? []
    readonly property var screens: o.screens ?? []
    signal picked(string id)
    readonly property var box: {
        const s = screens;
        const x = Math.min(...s.map(m => m.x)), y = Math.min(...s.map(m => m.y));
        return { x: x, y: y, w: Math.max(...s.map(m => m.x + m.w)) - x, h: Math.max(...s.map(m => m.y + m.h)) - y };
    }
    readonly property real scale_: Math.min((width - 8) / box.w, 250 / box.h)
    implicitHeight: box.h * scale_ + 26

    /// Where every panel stands on a screen: those of one edge behind each other,
    /// and those at the sides between the ones above and below.
    function place(screen) {
        const taken = { top: 0, bottom: 0, left: 0, right: 0 }, out = ({});
        const on = all.map((p, i) => [p, i]).filter(e => e[0].on.includes(screen.name) && !e[0].within); // drawers are closed
        const flat = e => ["top", "bottom"].includes(e[0].v.edge);
        for (const [p, i] of on.filter(flat).concat(on.filter(e => !flat(e)))) {
            const v = p.v, upright = v.edge === "left" || v.edge === "right";
            const near = upright ? taken.top : 0, far = upright ? taken.bottom : 0;
            const span = (upright ? screen.h : screen.w) - near - far;
            const off = ["floating", "orbit"].includes(v.design) ? v.margin : 0;
            // The parts, and what the flexible ones among them get.
            const fixed = p.parts.reduce((n, q) => n + Math.max(0, q.long), 0) + Math.max(0, p.parts.length - 1) * v.gap + 2 * v.pad;
            const loose = p.parts.filter(q => q.long < 0).length;
            const most = span - 2 * off;
            const long = v.fit === "fill" ? most : v.fit === "custom" ? most * v.length / 100 : Math.min(most, Math.max(fixed, v.thick));
            const squeeze = fixed > long ? long / fixed : 1, give = loose ? Math.max(0, long - fixed) / loose : 0;
            const start = near + (v.align === "start" ? off : v.align === "end" ? span - long - off : (span - long) / 2) + (v.fit === "fill" ? 0 : v.shift);
            const across = v.edge === "top" || v.edge === "left" ? taken[v.edge] + off : (upright ? screen.w : screen.h) - taken[v.edge] - off - v.thick;
            let at = v.pad * squeeze; const parts = [];
            // Without anything to fill the rest they stand together, as aligned.
            if (!loose && long > fixed) at += (long - fixed) / 2;
            for (const q of p.parts) { const l = q.long < 0 ? give : q.long * squeeze; parts.push({ at: at, long: l }); at += l + v.gap * squeeze }
            out[i] = { x: upright ? across : start, y: upright ? start : across, w: upright ? v.thick : long, h: upright ? long : v.thick, upright: upright, parts: parts };
            taken[v.edge] += v.hide === "always" ? v.thick + (off ? 2 * off : 0) : 0;
        }
        return out;
    }

    Repeater {
        model: root.screens.length
        Item {
            id: screen
            required property int index
            readonly property var me: root.screens[index] ?? { name: "", x: 0, y: 0, w: 1, h: 1 }
            readonly property bool main: me.name === root.o.main
            readonly property var places: root.place(me)
            x: (root.width - root.box.w * root.scale_) / 2 + (me.x - root.box.x) * root.scale_ + 3
            y: (me.y - root.box.y) * root.scale_
            width: me.w * root.scale_ - 6; height: me.h * root.scale_ - 6
            readonly property real k: width / me.w
            Rectangle {
                anchors.fill: parent
                radius: Look.round(8)
                gradient: Gradient { GradientStop { position: 0; color: Look.fade(Look.ink, 0.85) } GradientStop { position: 1; color: Look.fade(Look.mix(Look.bg, Look.second, 0.12), 0.85) } }
                border { width: 1; color: Look.fade(screen.main ? Look.accent : Look.line, screen.main ? 0.6 : 0.8); Behavior on color { ColorAnimation { duration: Look.slow } } }
            }
            Press {
                objectName: "screen " + screen.me.name
                anchors.centerIn: parent
                enabled: root.o.seen
                symbol: screen.main ? "star" : ""
                words: screen.me.name
                hint: screen.main ? (root.o.own ? "The main screen · press to let the shell choose" : "The main screen, chosen by the shell") : "Make this the main screen"
                onClicked: root.win.panel({ do: "main", screen: screen.main ? (root.o.own ? "" : screen.me.name) : screen.me.name })
            }
            Words { anchors { horizontalCenter: parent.horizontalCenter; top: parent.verticalCenter; topMargin: 15 } text: Math.round(screen.me.w) + "×" + Math.round(screen.me.h); color: Look.fade(Look.dim, 0.7); font.pixelSize: 10; visible: parent.height > 110 }
            Repeater {
                model: root.all.length
                Item {
                    id: panel
                    required property int index
                    readonly property var p: root.all[index]
                    readonly property var at: screen.places[index] ?? null
                    readonly property bool on: root.o.home === index
                    // It keeps its last place while it fades.
                    property var last: at ?? { x: 0, y: 0, w: 0, h: 0, upright: false, parts: [] }
                    onAtChanged: if (at) last = at
                    readonly property color tone: Look.tone(p?.v.tone)
                    readonly property bool far: p?.v.edge === "right" || p?.v.edge === "bottom"
                    x: last.x * screen.k - (last.upright && far ? width - last.w * screen.k : 0)
                    y: last.y * screen.k - (!last.upright && far ? height - last.h * screen.k : 0)
                    width: Math.max(last.upright ? 8 : 3, last.w * screen.k); height: Math.max(last.upright ? 3 : 8, last.h * screen.k)
                    opacity: at ? (p.v.hide === "always" ? 1 : 0.72) : 0
                    visible: opacity > 0
                    enabled: !!at
                    component Move: NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic }
                    Behavior on x { Move {} }
                    Behavior on y { Move {} }
                    Behavior on width { Move {} }
                    Behavior on height { Move {} }
                    Behavior on opacity { Move {} }
                    Rectangle {
                        anchors.fill: parent
                        radius: panel.p?.v.design === "plain" || panel.p?.v.fit === "fill" ? 0 : Look.round(Math.min(width, height) / 3)
                        color: Look.fade(Look.mix(Look.bg, panel.tone, 0.10), panel.p?.v.design === "bare" || panel.p?.v.design === "islands" ? 0.25 : 0.95)
                        border { width: 1; color: Look.fade(panel.tone, panel.on ? 0.95 : over.hovered ? 0.7 : 0.35); Behavior on color { ColorAnimation { duration: Look.quick } } }
                    }
                    Repeater {
                        model: panel.p?.parts.length ?? 0
                        Rectangle {
                            id: part
                            required property int index
                            readonly property var q: panel.p?.parts[index]
                            readonly property var spot: panel.last.parts[index] ?? { at: 0, long: 0 }
                            readonly property bool on: root.o.picked === q?.key
                            readonly property bool gap: q?.sort === "space"
                            readonly property real inset: Math.max(1, Math.min(panel.width, panel.height) * 0.2)
                            x: panel.last.upright ? inset : spot.at * screen.k
                            y: panel.last.upright ? spot.at * screen.k : inset
                            width: panel.last.upright ? panel.width - 2 * inset : Math.max(1, spot.long * screen.k)
                            height: panel.last.upright ? Math.max(1, spot.long * screen.k) : panel.height - 2 * inset
                            Behavior on x { Move {} }
                            Behavior on y { Move {} }
                            Behavior on width { Move {} }
                            Behavior on height { Move {} }
                            radius: Look.round(2)
                            color: gap ? (on ? Look.fade(Look.accent, 0.25) : "transparent") : on ? Look.accent : Look.fade(Look.tone(q?.v.tone), hover.hovered ? 0.75 : 0.38)
                            Behavior on color { ColorAnimation { duration: Look.quick } }
                            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: root.picked(part.q.key) }
                        }
                    }
                    HoverHandler { id: over; margin: 3; cursorShape: Qt.PointingHandCursor }
                    TapHandler { margin: 3; onTapped: point => { if (panel.p) root.picked(panel.p.key) } }
                }
            }
        }
    }
}
