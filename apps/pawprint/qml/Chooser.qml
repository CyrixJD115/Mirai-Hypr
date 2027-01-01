import QtQuick
import Rt
import "../den"
import "tools.js" as Tools

// What is chosen on the desk. One for all screens: each of them only shows its part.
// Everything here is in the desk's own units.
Item {
    id: root
    property var win
    property Studio studio
    readonly property var still: Rt.state.still ?? ({ all: { x: 0, y: 0, w: 1, h: 1 }, screens: [], things: [], pointer: null })
    readonly property var call: Rt.state.call ?? ({})
    /// Pixels for one unit, on the sharpest screen: the marks count in these.
    readonly property real fine: Math.max(1, ...still.screens.map(s => s.scale))

    // ---- how it is taken ----
    property bool pointer: call.how?.pointer ?? false
    property bool border: call.how?.border ?? true
    property bool shadow: call.how?.shadow ?? false
    property int delay: call.how?.delay ?? 0
    property bool desktop: call.sound?.desktop ?? true
    property bool microphone: call.sound?.microphone ?? false
    /// picture, words, codes or film.
    property string goal: ({ words: "words", codes: "codes", film: "film", toggle: "film" })[call.goal] ?? "picture"

    // ---- where the pointer is, and what lies there ----
    property real px: -1e6
    property real py: -1e6
    readonly property bool near: px > -1e5
    // What is under the pointer is lit before it moves.
    onStillChanged: if (!near && still.at && Rt.state.mode === "choose") over(still.at[0], still.at[1])
    Connections { target: root.win; function onModeChanged() { if (root.win.mode === "choose" && !root.near && root.still.at) root.over(root.still.at[0], root.still.at[1]) } }
    property string color: ""
    /// Only this kind is lit: window, panel, screen or desk.
    property string only: Rt.state.only ?? ""
    property int depth: 0
    function over(x, y) {
        px = x; py = y;
        win.latest("color", () => Rt.call("color", [x, y]).then(c => color = c ?? ""));
    }
    function has(p, x, y) { return x >= p.x && y >= p.y && x < p.x + p.w && y < p.y + p.h }
    readonly property var screen: still.screens.find(s => has(s, px, py)) ?? still.screens.find(s => s.focused) ?? still.screens[0] ?? null
    readonly property var under: {
        if (!near || !screen) return [];
        const full = p => p.w * p.h >= screen.w * screen.h * 0.98;
        // What fills the screen without being a window is the screen.
        const all = still.things.filter(t => has(t.place, px, py) && !(t.sort === "panel" && full(t.place)));
        all.push({ sort: "screen", id: screen.name, title: screen.name, app: "", place: { x: screen.x, y: screen.y, w: screen.w, h: screen.h } });
        if (still.screens.length > 1) all.push({ sort: "desk", id: "", title: "All screens", app: "", place: still.all });
        const some = only ? all.filter(t => t.sort === only) : all;
        return some;
    }
    readonly property var lit: under.length ? under[Math.min(depth, under.length - 1)] : null
    onOnlyChanged: depth = 0
    readonly property string first: under.length ? under[0].sort + under[0].id : ""
    onFirstChanged: depth = 0
    function deeper(by) { if (under.length > 1) depth = ((Math.min(depth, under.length - 1) + by) % under.length + under.length) % under.length }

    // ---- the region ----
    property var region: null
    /// The thing it is exactly, or null.
    property var thing: null
    readonly property var hole: region ?? lit?.place ?? null
    readonly property var now: region ? thing ?? { sort: "area", id: "", title: "Area", app: "", place: region } : lit
    function name(t) { return !t ? "" : t.sort === "window" ? t.title || t.app || "Window" : t.sort === "area" ? "Area" : t.title }
    /// Without a pointer: to the next thing in a direction.
    function walk(dx, dy) {
        const mid = p => ({ x: p.x + p.w / 2, y: p.y + p.h / 2 }), from = lit ? mid(lit.place) : { x: px, y: py };
        let best = null, off = Infinity;
        for (const t of still.things.filter(t => !only || t.sort === only).map(t => t.place).concat(only ? [] : still.screens)) {
            const c = mid(t), along = (c.x - from.x) * dx + (c.y - from.y) * dy, side = Math.abs((c.x - from.x) * dy) + Math.abs((c.y - from.y) * dx);
            if (along > 1 && along + side * 2 < off) { off = along + side * 2; best = c }
        }
        if (best) over(best.x, best.y);
        return true;
    }
    function clean(v) { return Math.round(v * fine) / fine }
    function within(r) {
        const a = still.all, x = clean(Math.max(a.x, r.x)), y = clean(Math.max(a.y, r.y));
        return { x: x, y: y, w: Math.max(1, clean(Math.min(a.x + a.w, r.x + r.w)) - x), h: Math.max(1, clean(Math.min(a.y + a.h, r.y + r.h)) - y) };
    }
    function set(r, t) { region = r ? within(r) : null; thing = t ?? null }
    /// Exactly a thing, to be marked before it is taken.
    function hold(t) { if (t) set(t.place, t) }
    function what(sort) {
        if (sort === "area") { only = ""; set(null); return }
        if (sort === "desk") { only = ""; hold({ sort: "desk", id: "", title: "All screens", app: "", place: still.all }); return }
        if (sort === "screen") { only = ""; const s = screen; if (s) hold({ sort: "screen", id: s.name, title: s.name, app: "", place: { x: s.x, y: s.y, w: s.w, h: s.h } }); return }
        set(null);
        only = only === sort ? "" : sort;
    }

    // ---- with the pointer ----
    property string grip: ""        // new, move, or a corner or side
    property var from: null
    readonly property bool dragging: grip !== "" && moved
    property bool moved: false
    function press(x, y, name, mods) { from = { x: x, y: y, r: region ? Object.assign({}, region) : null, t: thing }; grip = name; moved = false }
    readonly property var edges: {
        const xs = [], ys = [];
        for (const p of still.things.filter(t => t.place.w * t.place.h > 2500).map(t => t.place).concat(still.screens)) { xs.push(p.x, p.x + p.w); ys.push(p.y, p.y + p.h) }
        return { x: xs, y: ys };
    }
    function snap(v, all, mods) {
        if (mods & Qt.ControlModifier) return v;
        let best = v, off = 7;
        for (const e of all) if (Math.abs(e - v) < off) { off = Math.abs(e - v); best = e }
        return best;
    }
    function drag(x, y, mods) {
        if (!grip) return;
        if (!moved && Math.hypot(x - from.x, y - from.y) < 4) return;
        moved = true;
        const r = from.r;
        if (grip === "new") {
            let ex = snap(x, edges.x, mods), ey = snap(y, edges.y, mods);
            const sx = snap(from.x, edges.x, mods), sy = snap(from.y, edges.y, mods);
            if (mods & Qt.ShiftModifier) { const s = Math.max(Math.abs(ex - sx), Math.abs(ey - sy)); ex = sx + s * (ex < sx ? -1 : 1); ey = sy + s * (ey < sy ? -1 : 1) }
            set({ x: Math.min(sx, ex), y: Math.min(sy, ey), w: Math.abs(ex - sx), h: Math.abs(ey - sy) });
        } else if (grip === "move") {
            const a = still.all;
            let nx = r.x + x - from.x, ny = r.y + y - from.y;
            const l = snap(nx, edges.x, mods), t = snap(ny, edges.y, mods);
            nx = l !== nx ? l : snap(nx + r.w, edges.x, mods) - r.w;
            ny = t !== ny ? t : snap(ny + r.h, edges.y, mods) - r.h;
            set({ x: Math.max(a.x, Math.min(a.x + a.w - r.w, nx)), y: Math.max(a.y, Math.min(a.y + a.h - r.h, ny)), w: r.w, h: r.h });
        } else {
            let l = r.x, t = r.y, e = r.x + r.w, b = r.y + r.h;
            // Beyond the other side it goes on there.
            if (grip.includes("w")) l = snap(r.x + x - from.x, edges.x, mods);
            if (grip.includes("e")) e = snap(r.x + r.w + x - from.x, edges.x, mods);
            if (grip.includes("n")) t = snap(r.y + y - from.y, edges.y, mods);
            if (grip.includes("s")) b = snap(r.y + r.h + y - from.y, edges.y, mods);
            if (mods & Qt.ShiftModifier && r.w > 0 && r.h > 0) {
                const w = Math.abs(e - l), h = Math.abs(b - t), k = grip.length === 1 ? (/[we]/.test(grip) ? w / r.w : h / r.h) : Math.max(w / r.w, h / r.h);
                if (grip.includes("w")) l = e - r.w * k; else e = l + r.w * k;
                if (grip.includes("n")) t = b - r.h * k; else b = t + r.h * k;
            }
            set({ x: Math.min(l, e), y: Math.min(t, b), w: Math.abs(e - l), h: Math.abs(b - t) });
        }
    }
    function release(x, y) {
        const was = grip;
        grip = "";
        if (was === "new" && !moved) {
            // A click takes what is lit. With a region it means: another one.
            if (from.r) set(null); else if (lit) { hold(lit); take("") }
        }
        moved = false;
    }
    function resize(w, h) { if (region) set({ x: region.x, y: region.y, w: Math.max(1, w), h: Math.max(1, h) }) }
    function nudge(dx, dy, size) {
        if (!region) return false;
        const r = region, a = still.all, one = 1 / fine;
        if (size) set({ x: r.x, y: r.y, w: Math.max(one, r.w + dx * one), h: Math.max(one, r.h + dy * one) });
        else set({ x: Math.max(a.x, Math.min(a.x + a.w - r.w, r.x + dx * one)), y: Math.max(a.y, Math.min(a.y + a.h - r.h, r.y + dy * one)), w: r.w, h: r.h });
        return true;
    }

    // ---- off it goes ----
    property bool leaving: false
    function take(act) {
        const t = now;
        if (leaving || !t) return;
        studio.finish();
        const to = act || ({ words: "words", codes: "codes", film: "film" })[goal] || "";
        const p = t.place, args = {
            act: to, place: { x: p.x, y: p.y, w: p.w, h: p.h }, sort: t.sort, id: t.id, title: t.sort === "window" ? t.app : t.title,
            how: { pointer: pointer, border: border, shadow: shadow, delay: delay }, sound: { desktop: desktop, microphone: microphone }
        };
        leaving = true;
        win.taken(args);
    }
    function leave() { if (!leaving) { leaving = true; win.gone() } }

    // ---- by keys ----
    function key(event) {
        const ctrl = event.modifiers & Qt.ControlModifier, shift = event.modifiers & Qt.ShiftModifier, alt = event.modifiers & Qt.AltModifier, far = shift ? 10 : 1;
        if (studio.typing) return false;
        if (event.key === Qt.Key_Escape) { if (!studio.cancel()) { if (studio.tool) studio.pick(""); else leave() } return true }
        if (studio.key(event)) return true;
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { take(""); return true }
        if (ctrl) {
            if (event.key === Qt.Key_C) take("copy"); else if (event.key === Qt.Key_S) take("save"); else if (event.key === Qt.Key_E) take("edit");
            else if (event.key === Qt.Key_A) what("desk"); else return false;
            return true;
        }
        switch (event.key) {
        case Qt.Key_Left: return region ? nudge(-far, 0, alt) : walk(-1, 0);
        case Qt.Key_Right: return region ? nudge(far, 0, alt) : walk(1, 0);
        case Qt.Key_Up: return region ? nudge(0, -far, alt) : walk(0, -1);
        case Qt.Key_Down: return region ? nudge(0, far, alt) : walk(0, 1);
        case Qt.Key_Tab: if (region) return false; deeper(1); return true;
        case Qt.Key_Backtab: if (region) return false; deeper(-1); return true;
        case Qt.Key_Space: if (region) return false; hold(lit); return true;
        case Qt.Key_C: if (color) { Rt.call("words.copy", color); win.say(color + " copied") } return true;
        }
        const kind = ({ w: "window", p: "panel", s: "screen", d: "desk" })[event.text];
        if (kind && !region) { what(kind); return true }
        const tool = Tools.byKey(event.text.toUpperCase());
        if (tool && region && goal !== "film" && !["select", "crop"].includes(tool.id)) { studio.pick(studio.tool === tool.id ? "" : tool.id); return true }
        if (tool?.id === "select" && region) { studio.pick("select"); return true }
        return false;
    }
}
