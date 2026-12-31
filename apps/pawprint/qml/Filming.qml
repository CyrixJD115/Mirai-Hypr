import QtQuick
import Rt
import "../den"

// From the count to the end of a film: what is filmed, how far it is, and where the
// little pill has room without getting into the picture.
Item {
    id: root
    property var win
    readonly property var still: Rt.state.still ?? ({ screens: [], things: [], all: { x: 0, y: 0, w: 1, h: 1 } })
    /// What was chosen, until it begins.
    property var args: null
    property int count: 0
    readonly property bool counting: args !== null
    readonly property bool on: !counting && win.mode === "filming"
    readonly property var o: Rt.state.film ?? ({ ms: 0, bytes: 0, paused: false, finishing: false, done: 0, place: null })
    /// From the count on the same, also in the moment before the recorder says where it is.
    property var last: null
    readonly property var place: counting ? args.place : (win.mode === "filming" ? o.place : null) ?? last
    readonly property bool hold: o.paused ?? false
    property bool ending: false
    readonly property bool working: ending || (o.finishing ?? false)

    // ---- the count ----

    property real began: 0
    function begin(a) { last = a.place; args = a; count = Math.max(3, a.how.delay); a.how.delay = 0; began = Date.now(); tick.restart() }
    Timer { id: tick; interval: 1000; repeat: true; onTriggered: { root.count--; if (root.count <= 0) root.go() } }
    function go() {
        if (!counting) return;
        tick.stop();
        const a = args;
        // The number has to be gone before the first picture.
        args = null; starting = true;
        first.args = a; first.restart();
    }
    property bool starting: false
    Timer { id: first; property var args; interval: 90; onTriggered: Rt.call("take", args).then(() => root.starting = false, e => Rt.call("fail", e.message)) }
    function cancel() { tick.stop(); args = null; Rt.call("quit") }

    // ---- the film ----

    /// Its real length: what the recorder said, and what went by since.
    property real heard: 0
    property real ms: 0
    onOChanged: { heard = Date.now(); clock() }
    function clock() { ms = (o.ms ?? 0) + (hold || working ? 0 : Date.now() - heard) }
    Timer { running: root.on && !root.hold && !root.working; repeat: true; interval: 200; onTriggered: root.clock() }
    onOnChanged: if (on) Rt.call("film.watch").then(() => { if (!root.ending) Rt.call("quit") }, e => root.win.say(e.message, true))
    Component.onCompleted: if (on) onChanged()
    function stop() { if (working) return; ending = true; Rt.call("film.stop").catch(e => Rt.call("fail", e.message)) }
    function pause() { if (!working) Rt.call("film.pause", !hold).catch(e => win.say(e.message, true)) }

    // ---- where the pill goes ----

    readonly property size pill: Qt.size(410, 60)
    /// The edge of a screen where it is not in the film: { screen, edge }. Nothing when all of it is filmed.
    readonly property var spot: {
        const r = place;
        if (!r) return null;
        const meets = (a, b) => a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
        const here = still.screens.filter(s => meets(s, r)), rest = still.screens.filter(s => !meets(s, r));
        const w = pill.width, h = pill.height;
        for (const s of here.concat(rest)) {
            const bars = still.things.filter(t => t.sort === "panel" && t.screen === s.name && t.place.w * t.place.h < s.w * s.h * 0.3).map(t => t.place);
            // As far from the edge as the panels there reach.
            const low = Math.max(0, ...bars.filter(b => b.y + b.h > s.y + s.h - 4 && b.w > b.h).map(b => b.h)), high = Math.max(0, ...bars.filter(b => b.y < s.y + 4 && b.w > b.h).map(b => b.h));
            const x = s.x + (s.w - w) / 2;
            if (!meets({ x: x, y: s.y + s.h - low - h - 18, w: w, h: h + 18 }, r)) return { screen: s.name, edge: "bottom", off: low + 10 };
            if (!meets({ x: x, y: s.y + high, w: w, h: h + 18 }, r)) return { screen: s.name, edge: "top", off: high + 10 };
        }
        return null;
    }
    /// Before it begins it may stand anywhere.
    readonly property var at: spot ?? (counting ? { screen: (still.screens.find(s => s.focused) ?? still.screens[0])?.name, edge: "bottom", off: 40 } : null)
    readonly property bool hidden: spot === null
}
