import QtQuick
import Rt
import "../den"
import "tools.js" as Tools

// What is being drawn, whichever window it happens in: the tool and how it is set,
// the mark that is chosen, and the one that is under way. Points are the picture's pixels.
Item {
    id: root
    property var win
    /// Without a tool the pointer belongs to whoever holds this.
    property string tool: ""
    /// Pixels of the picture for what looks like one.
    property real unit: 1
    /// Kept between two starts, by tool.
    property var sets: Rt.state.tools ?? ({})
    property int sel: 0
    readonly property var row: { rows.stamp; return sel ? rows.find(sel) : null }
    /// While it is dragged or typed, with the tile that Rust drew of it.
    property var draft: null
    property var shown: null
    property bool typing: false
    readonly property bool busy: draft !== null || typing
    readonly property var mark: draft ?? row?.mark ?? null
    /// What the options show: those of the chosen mark, or of the next one.
    readonly property string kind: tool && tool !== "select" && tool !== "crop" ? tool : row?.tool ?? ""
    readonly property var has: kind ? Tools.of(kind).has ?? [] : []

    /// The rows of the list by their key. Bindings look at `stamp` to hear of a change.
    QtObject {
        id: rows
        property int stamp: 0
        readonly property var model: Rt.lists.marks ?? null
        function find(key) {
            for (let i = 0; i < (model?.count ?? 0); i++) { const r = model.get(i); if (r.key === key) return Object.assign({ tool: r.mark.tool, index: i }, r) }
            return null;
        }
    }
    readonly property int count: { rows.stamp; return rows.model?.count ?? 0 }
    Connections {
        target: rows.model
        ignoreUnknownSignals: true
        function onDataChanged() { rows.stamp++ }
        function onRowsInserted() { rows.stamp++ }
        function onRowsRemoved() { rows.stamp++ }
        function onRowsMoved() { rows.stamp++ }
        function onLayoutChanged() { rows.stamp++ }
        function onModelReset() { rows.stamp++ }
    }
    onCountChanged: if (sel && !row && !draft) sel = 0

    // ---- how a tool is set ----

    function hex(c) { const p = n => Math.round(n * 255).toString(16).padStart(2, "0"); return ("#" + p(c.r) + p(c.g) + p(c.b)).toUpperCase() }
    function named(ink) { return ink === "amber" ? hex(Look.tone("amber")) : ink === "ink" ? hex(Look.ink) : ink ? ink : hex(Look.accent) }
    function bytes(ink) { const c = Qt.color(ink); return [c.r, c.g, c.b].map(v => Math.round(v * 255)) }
    function setting(tool, key) {
        const first = { ink: "", width: 4, fill: 0, clear: 1, shadow: true, head: "end", size: 24, force: 0.5, words: "", mono: false };
        return sets[tool]?.[key] ?? Tools.of(tool).is?.[key] ?? first[key];
    }
    /// What is set now, for the options. Sizes as they look, colours as #RRGGBB.
    function value(key) {
        const m = kind === row?.tool || draft ? mark : null;
        if (m) return key === "ink" ? hex(Qt.rgba(m.ink[0] / 255, m.ink[1] / 255, m.ink[2] / 255, 1)) : key === "width" || key === "size" ? m[key] / unit : m[key];
        const v = setting(kind, key);
        return key === "ink" ? named(v) : v;
    }
    function set(key, v) {
        const name = kind;
        if (!name) return;
        if (!(key === "words" && name === "text")) {
            const next = Object.assign({}, sets);
            next[name] = Object.assign({}, next[name], { [key]: v });
            sets = next;
            save.restart();
        }
        const real = key === "ink" ? bytes(v) : key === "width" || key === "size" ? v * unit : v;
        if (typing) { draft = Object.assign({}, draft, { [key]: real }); ask(); return }
        const now = row;
        if (now && now.tool === name) {
            // From the last that was sent: the list may be a moment behind.
            const m = Object.assign({}, sent?.id === now.key ? sent : now.mark, { [key]: real });
            sent = m;
            win.latest("mark", () => win.ask("mark.put", [m, "set " + key]).then(() => { if (root.sent === m) root.sent = null }));
        }
    }
    property var sent: null
    Timer { id: save; interval: 700; onTriggered: Rt.call("remember", root.sets) }
    function flush() { if (save.running) { save.stop(); Rt.call("remember", sets) } }

    function make(tool, at) {
        const m = { id: 0, tool: tool, at: at };
        for (const k of ["fill", "clear", "shadow", "head", "force", "words", "mono"]) m[k] = setting(tool, k);
        for (const k of ["width", "size"]) m[k] = setting(tool, k) * unit;
        m.ink = bytes(named(setting(tool, "ink")));
        return m;
    }

    // ---- drawing: Rust says how it looks, one request at a time ----

    property bool asking: false
    property bool again: false
    property int turn: 0
    function ask() {
        if (!draft) return;
        if (asking) { again = true; return }
        asking = true; again = false;
        const now = turn;
        Rt.call("draft", draft).then(t => { if (now === turn && draft) shown = t; next() }, e => next());
    }
    function next() { asking = false; if (again) ask() }
    function begin(m) { turn++; draft = m; ask() }
    function drop() { turn++; draft = null; shown = null; typing = false; }
    /// It belongs to the picture now. Its tile stays until the list has one.
    function commit() {
        const m = draft, now = turn;
        if (!m) return;
        typing = false;
        return win.ask("mark.put", [m, ""]).then(id => { if (now === turn) { draft = null; shown = null; turn++ } if (id) sel = id; return id });
    }

    property var from: null         // where the pointer went down
    property var was: null          // the mark as it was then
    property string way: ""         // draw, move, or the handle that is held
    function dist(a, b) { return Math.hypot(a.x - b.x, a.y - b.y) }

    /// `px` is how large a pixel of the screen is in the picture.
    function press(p, px, mods) {
        if (typing) { finish(); return }
        from = p; way = "";
        if (tool === "select") {
            const held = { p: p };
            from = held.p;
            Rt.call("mark.at", [p.x, p.y, 5 * px]).then(id => {
                sel = id ?? 0;
                if (from === held.p && id) { was = row?.mark ?? null; way = was ? "move" : "" }
            });
            return;
        }
        if (!tool || tool === "crop") return;
        sel = 0;
        if (tool === "text") { type(make("text", [[p.x, p.y - setting("text", "size") * unit * 0.65]])); return }
        way = "draw";
        const at = Tools.placed(tool) ? [[p.x, p.y]] : [[p.x, p.y], [p.x, p.y]];
        const m = make(tool, at);
        if (tool === "stamp") m.at = [[p.x - m.size * 0.3, p.y - m.size * 0.65]];
        if (Tools.placed(tool) || Tools.drawn(tool)) begin(m); else { turn++; draft = m }
    }
    function drag(p, px, mods) {
        if (!from) return;
        const dx = p.x - from.x, dy = p.y - from.y, straight = mods & Qt.ShiftModifier;
        if (way === "draw") {
            const m = Object.assign({}, draft);
            if (Tools.placed(m.tool)) m.at = [[draft.at[0][0] + p.x - (was?.x ?? from.x), draft.at[0][1] + p.y - (was?.y ?? from.y)]];
            else if (Tools.drawn(m.tool) && !straight) {
                const last = draft.at[draft.at.length - 1];
                if (Math.hypot(last[0] - p.x, last[1] - p.y) < 1.5 * px) return;
                m.at = draft.at.concat([[p.x, p.y]]);
            } else m.at = [draft.at[0], corner(m.tool, draft.at[0], p, straight)];
            if (Tools.placed(m.tool)) was = p;
            draft = m;
            ask();
        } else if (way === "move" && was) {
            if (!draft && Math.hypot(dx, dy) < 3 * px) return;
            draft = Object.assign({}, was, { at: was.at.map(q => [q[0] + dx, q[1] + dy]) });
            ask();
        } else if (way && was) {
            draft = held(was, way, p, straight);
            ask();
        }
    }
    /// The other end, straight or square when asked for.
    function corner(tool, a, p, straight) {
        let dx = p.x - a[0], dy = p.y - a[1];
        if (straight && (Tools.boxed(tool))) { const s = Math.max(Math.abs(dx), Math.abs(dy)); dx = s * (dx < 0 ? -1 : 1); dy = s * (dy < 0 ? -1 : 1) }
        else if (straight) { const long = Math.hypot(dx, dy), step = Math.PI / 12, to = Math.round(Math.atan2(dy, dx) / step) * step; dx = long * Math.cos(to); dy = long * Math.sin(to) }
        return [a[0] + dx, a[1] + dy];
    }
    function release(p, px) {
        if (!from) return;
        const small = dist(from, p) < 4 * px;
        if (way === "draw" && small && !Tools.placed(draft.tool) && !Tools.drawn(draft.tool)) drop();
        else if (way && draft) commit();
        from = null; was = null; way = "";
    }
    function cancel() {
        if (typing) { drop(); return true }
        if (draft) { drop(); from = null; was = null; way = ""; return true }
        if (sel) { sel = 0; return true }
        return false;
    }

    // ---- a mark that is there, by its handles ----

    /// `name`: a (one end), b (the other), turn, size, or corners and sides: nw n ne e se s sw w.
    function grab(name, p) { if (!row) return; from = p; was = row.mark; was0 = row.hold; way = name; turn++ }
    property var was0: null
    function held(m, name, p, straight) {
        const h = was0, c = { x: h.x + h.w / 2, y: h.y + h.h / 2 };
        if (name === "turn") {
            let deg = Math.atan2(p.y - c.y, p.x - c.x) * 180 / Math.PI + 90;
            if (straight) deg = Math.round(deg / 15) * 15; else if (Math.abs(deg - Math.round(deg / 90) * 90) < 2.5) deg = Math.round(deg / 90) * 90;
            return Object.assign({}, m, { turn: ((deg + 180) % 360 + 360) % 360 - 180 });
        }
        if (name === "a") return Object.assign({}, m, { at: [m.tool === "lens" ? [p.x, p.y] : corner(m.tool, m.at[1], p, straight), ...m.at.slice(1)] });
        if (name === "b") return Object.assign({}, m, { at: [...m.at.slice(0, -1), m.tool === "lens" ? [p.x, p.y] : corner(m.tool, m.at[0], p, straight)] });
        if (name === "size") {
            if (m.tool === "lens") return Object.assign({}, m, { size: Math.max(16, dist(p, { x: m.at[1][0], y: m.at[1][1] })) });
            const k = Math.max(0.15, dist(p, c) / Math.max(1, dist(from, c))), size = Math.max(6, Math.min(600, m.size * k));
            if (m.tool === "number") return Object.assign({}, m, { size: size });
            // Around its middle.
            const w = h.w * size / m.size, t = h.h * size / m.size;
            return Object.assign({}, m, { size: size, at: [[c.x - w / 2, c.y - t / 2]] });
        }
        // A corner or a side: the one across from it stays where it is, also when turned.
        const q = Tools.rotated(p, c, -h.turn);
        let l = h.x, t = h.y, r = h.x + h.w, b = h.y + h.h;
        if (name.includes("w")) l = Math.min(q.x, r - 2);
        if (name.includes("e")) r = Math.max(q.x, l + 2);
        if (name.includes("n")) t = Math.min(q.y, b - 2);
        if (name.includes("s")) b = Math.max(q.y, t + 2);
        if (straight && name.length === 2 && h.w > 0 && h.h > 0) {
            const k = Math.max((r - l) / h.w, (b - t) / h.h);
            if (name.includes("w")) l = r - h.w * k; else r = l + h.w * k;
            if (name.includes("n")) t = b - h.h * k; else b = t + h.h * k;
        }
        const mid = Tools.rotated({ x: (l + r) / 2, y: (t + b) / 2 }, c, h.turn), w = r - l, tall = b - t;
        return Object.assign({}, m, { at: [[mid.x - w / 2, mid.y - tall / 2], [mid.x + w / 2, mid.y + tall / 2]] });
    }

    // ---- words ----

    signal typed()
    function type(m) { begin(m); typing = true; typed() }
    function write(words) { if (typing && words !== draft.words) { draft = Object.assign({}, draft, { words: words }); ask() } }
    /// They are put down, or go when there are none.
    function finish() {
        if (!typing) return;
        if (draft.words.trim()) { commit(); return }
        const id = draft.id;
        drop();
        if (id) win.ask("mark.remove", id);
    }
    function retype() { const r = row; if (r?.tool === "text") type(Object.assign({}, r.mark)) }

    // ---- by keys ----

    function nudge(dx, dy) {
        if (!row || draft) return false;
        const m = Object.assign({}, sent?.id === sel ? sent : row.mark);
        m.at = m.at.map(q => [q[0] + dx * unit, q[1] + dy * unit]);
        sent = m;
        win.latest("mark", () => win.ask("mark.put", [m, "nudge"]).then(() => { if (root.sent === m) root.sent = null }));
        return true;
    }
    function remove() { if (!sel || draft) return false; const id = sel; sel = 0; win.ask("mark.remove", id); return true }
    function double() { if (sel) win.ask("mark.double", sel).then(id => { if (id) sel = id }) }
    function order(by) { if (sel) win.ask("mark.order", [sel, by]) }
    function undo(back) { if (typing) { drop(); return } win.ask("undo", back) }
    function pick(id) { if (typing) finish(); if (tool !== id) { drop(); tool = id } if (id !== "select") sel = 0 }

    /// True when the key was for the marks. The holder has looked at its own before.
    function key(event) {
        const ctrl = event.modifiers & Qt.ControlModifier, shift = event.modifiers & Qt.ShiftModifier, far = shift ? 10 : 1;
        if (typing) return false;
        if (ctrl) {
            if (event.key === Qt.Key_Z) { undo(!shift); return true }
            if (event.key === Qt.Key_Y) { undo(false); return true }
            if (event.key === Qt.Key_D && sel) { double(); return true }
            return false;
        }
        switch (event.key) {
        case Qt.Key_Left: return nudge(-far, 0);
        case Qt.Key_Right: return nudge(far, 0);
        case Qt.Key_Up: return nudge(0, -far);
        case Qt.Key_Down: return nudge(0, far);
        case Qt.Key_Delete: case Qt.Key_Backspace: return remove();
        case Qt.Key_PageUp: if (sel) { order(shift ? 999 : 1); return true } return false;
        case Qt.Key_PageDown: if (sel) { order(shift ? -999 : -1); return true } return false;
        case Qt.Key_F2: if (row?.tool === "text") { retype(); return true } return false;
        }
        return false;
    }
}
