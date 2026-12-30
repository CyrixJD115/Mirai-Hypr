import QtQuick
import Quickshell
import qs.core
import qs.parts

// Lays out the parts of a panel: in a row, with what is flexible taking the rest.
// All of it is counted in resting places. What grows under the pointer moves them
// apart afterwards, so the thing pointed at stays where it is.
Item {
    id: root
    required property var host
    readonly property bool vertical: host.vertical
    readonly property var parts: host.me?.parts ?? []

    // One that is gone stays until it has folded up.
    property var slots: []
    onPartsChanged: gather()
    Component.onCompleted: { gather(); calm.start() }
    property bool settled: false
    Timer { id: calm; interval: 700; onTriggered: root.settled = true }
    function gather() {
        const now = parts.map(q => ({ key: q.id, me: q, leaving: false }));
        if (settled) slots.forEach((s, i) => {
            if (parts.some(q => q.id === s.key)) return;
            // Not where it was moved to another panel: it is there already.
            const at = now.findIndex(n => slots.slice(i + 1).some(o => o.key === n.key));
            now.splice(at < 0 ? now.length : at, 0, { key: s.key, me: s.me, leaving: true });
        });
        slots = now;
    }
    property var gone: []
    function forget(key) { gone.push(key); Qt.callLater(sweep) }
    function sweep() { const out = gone; gone = []; slots = slots.filter(s => !s.leaving || !out.includes(s.key)) }

    readonly property real gap: host.opt("gap")
    readonly property real framePad: vertical ? 7 : 11
    readonly property bool frames: host.opt("frames")
    readonly property int moving: { let n = 0; for (let i = 0; i < rep.count; i++) if (rep.itemAt(i)?.growing) n++; return n }

    // The gap where the dragged one would go.
    readonly property int hole: Panels.drop && Panels.drop.panel === host.pid && Panels.drop.screen === host.screenName ? Panels.drop.index : -1
    property real holeSize: hole >= 0 ? 44 : 0
    Behavior on holeSize { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
    property int lastHole: -1
    onHoleChanged: if (hole >= 0) lastHole = hole

    /// What the others leave for one that shortens itself. Such a one counts with the
    /// most it could take, and not with what it has: they would wait for each other.
    function roomFor(key) {
        if (host.span <= 0) return Infinity;
        const all = host.opt("fit") === "custom" ? Math.min(host.most, host.span * host.opt("length") / 100) : host.most;
        const others = [];
        let sum = 0, strips = 0, me = null;
        for (let i = 0; i < rep.count; i++) if (rep.itemAt(i)?.modelData.key === key) me = rep.itemAt(i);
        for (let i = 0; i < rep.count; i++) {
            const s = rep.itemAt(i);
            if (!s || s === me || !s.wanted) continue;
            sum += gap + (framed(s) ? framePad : 0);
            if (s.kind === "apps" && me?.kind === "apps") strips++;
            else if (s.ideal > 0) { others.push(s.ideal); sum += s.before + s.after }
            else sum += (s.flexible ? 0 : s.cap || s.wish) + s.before + s.after;
        }
        if (me?.ideal > 0) { // the small ones get all they want, and the large ones the same
            let left = all - host.pad * 2 - sum, n = others.length + 1;
            for (const v of [...others, me.ideal].sort((a, b) => a - b)) { if (v > left / n) return Math.max(60, left / n); left -= v; n-- }
            return Infinity;
        }
        for (const v of others) sum += Math.min(v, all / 4);
        return Math.max(60, (all - host.pad * 2 - sum) / (strips + 1));
    }
    function framed(s) { return root.frames && !s.flexible && s.opt("frame") !== "none" }

    /// { at: { key: { from, size } }, runs: [{ key, from, to }], length, crowded, flex: [[from, to]] }
    readonly property var plan: {
        const fits = host.opt("fit") === "content";
        const avail = fits ? 0 : host.given - host.pad * 2;
        let list = [], index = 0;
        for (let i = 0; i < rep.count; i++) {
            const s = rep.itemAt(i);
            if (!s) continue;
            if (!s.modelData.leaving && !s.held) { if (index === lastHole && holeSize > 0) list.push({ hole: true, size: holeSize, grown: 1 }); index++ }
            if (s.grown <= 0) continue;
            list.push({ s: s, key: s.modelData.key, grown: s.grown, flex: s.flexible, size: s.flexible ? 0 : s.wish, before: s.before, after: s.after, frame: framed(s) ? s.opt("frame") : "", keep: Panels.kind(s.kind)?.keep ?? 5, tight: s.kind === "line" });
        }
        if (index <= lastHole && holeSize > 0) list.push({ hole: true, size: holeSize, grown: 1 });

        const crowded = [];
        let out;
        for (;;) {
            out = measure(list);
            if (fits ? out.length <= host.most - host.pad * 2 : out.length <= avail + 0.5) break;
            if (Panels.editing) break;
            let worst = null;
            for (const it of list) if (!it.hole && !it.flex && (!worst || it.keep <= worst.keep)) worst = it;
            if (!worst || list.filter(it => !it.flex).length < 2) break;
            crowded.push(worst.key);
            list = list.filter(it => it !== worst);
        }

        // What is left goes to the flexible ones. Two of them keep what is
        // between them in the middle: the island or the workspaces exactly so.
        const left = Math.max(0, avail - out.length), flex = list.filter(it => it.flex);
        if (left > 0 && !fits) {
            if (flex.length === 0) out.start = { start: 0, center: left / 2, end: left }[host.opt("align")] ?? 0;
            else if (flex.length === 2) {
                const [a, b] = flex, pivot = list.find(it => it.s?.kind === "island" && it.from > a.from && it.from < b.from) ?? list.find(it => it.s?.kind === "workspaces" && it.from > a.from && it.from < b.from);
                const middle = pivot ? pivot.from + pivot.size / 2 : (a.from + b.from) / 2;
                a.size = Math.max(0, Math.min(left, avail / 2 - middle));
                b.size = left - a.size;
            } else for (const it of flex) it.size = left / flex.length;
            const start = out.start;
            out = measure(list);
            out.start = start;
        }
        const at = {}, move = host.pad + out.start;
        for (const it of list) if (it.key) at[it.key] = { from: it.from + move, size: it.size * it.grown };
        return { at: at, runs: out.runs.map(r => ({ key: r.key, from: r.from + move, to: r.to + move })), length: out.length, crowded: crowded, total: out.length + host.pad * 2,
            flex: flex.map(it => [it.from + move, it.from + move + it.size]),
            zoom: list.filter(it => it.s?.zooms).map(it => [it.from + move, it.from + move + it.size * it.grown]) };
    }
    function measure(list) {
        const runs = [];
        let at = 0, last = null, run = null;
        const close = () => { if (run) { at += run.pad; run.to = at; run = null } };
        for (const it of list) {
            const joins = run && it.frame === "shared" && run.shared;
            if (!joins) close();
            if (last) at += gap * Math.min(it.grown, last.grown) * (it.flex || last.flex || it.tight || last.tight ? 0.5 : 1);
            if (it.frame && !joins) { run = { key: it.key, from: at, to: at, shared: it.frame === "shared", pad: (it.frame === "alone" ? 5 : framePad) * it.grown }; runs.push(run); at += run.pad }
            at += (it.before ?? 0) * it.grown;
            it.from = at;
            at += it.size * it.grown + (it.after ?? 0) * it.grown;
            last = it;
        }
        close();
        return { length: at, runs: runs, start: 0 };
    }

    // ---- under the pointer ----

    readonly property real lens: 2.4 * (host.icon + 10)
    property real strength: host.pointer >= 0 && host.magnify > 0 && !Panels.editing ? host.magnify * host.icon / (host.icon + 10) : 0
    Behavior on strength { NumberAnimation { duration: Theme.fast * 0.75; easing.type: Easing.OutCubic } }
    property real aim: 0 // the last place pointed at, while it shrinks back
    Binding { target: root; property: "aim"; value: host.pointer - host.begin; when: host.pointer >= 0 }

    // The integral of (1 - x²)², flat outside the lens. Shared bounds move, so
    // targets grow with the picture and never overlap.
    function swell(at) { const x = Math.max(-1, Math.min(1, (at - aim) / lens)); return lens * x * (1 - x * x * (2 / 3 - x * x / 5)) }
    function project(at) {
        if (strength === 0 || plan.zoom.length === 0) return at;
        const [lo, hi] = at < aim ? [at, aim] : [aim, at];
        let sum = 0;
        for (const [a, b] of plan.zoom) { const from = Math.max(a, lo), to = Math.min(b, hi); if (to > from) sum += swell(to) - swell(from) }
        if (host.fits) return at + (at < aim ? -1 : 1) * strength * sum;
        // In a panel that keeps its length the free room gives way.
        for (const [a, b] of plan.flex) if (b - a > 40 && ((aim <= a && at >= b) || (aim >= b && at <= a))) return at;
        return at + (at < aim ? -1 : 1) * strength * sum;
    }

    // ---- where something let go would land ----

    /// The index among the others for a place along the panel.
    function indexAt(at) {
        let index = 0;
        for (let i = 0; i < rep.count; i++) {
            const s = rep.itemAt(i);
            if (!s || s.modelData.leaving || s.held) continue;
            if (s.grown > 0 && at < s.rest + s.size / 2) return index;
            index++;
        }
        return index;
    }
    /// What can be pressed, from the beginning to the end: the buttons in a part, or
    /// the part itself. For the keyboard and a controller.
    function stops() {
        const out = [];
        const inside = (item, s) => {
            for (const c of Array.from(item.children)) {
                if (!c.visible || c.opacity === 0 || !c.enabled) continue;
                if (c.Accessible.role === Accessible.Button && c.width > 4 && c.height > 4) out.push({ item: c, name: c.Accessible.name, press: () => c.Accessible.pressAction(), slot: s });
                else inside(c, s);
            }
        };
        const all = [];
        for (let i = 0; i < rep.count; i++) { const s = rep.itemAt(i); if (s?.part && s.place && s.wanted && s.there > 0.5 && !s.flexible && !["line", "island"].includes(s.kind)) all.push(s) }
        for (const s of all.sort((a, b) => a.rest - b.rest)) {
            const n = out.length;
            if (s.part.ownInput) inside(s.part, s);
            if (out.length === n) out.push({ item: s, name: s.part.Accessible.name || Panels.kind(s.kind)?.title || s.kind, press: () => s.press(), slot: s });
        }
        return out;
    }
    function slotOf(id) { for (let i = 0; i < rep.count; i++) { const s = rep.itemAt(i); if (s?.modelData.key === id) return s } return null }
    function slotAt(at) { for (let i = 0; i < rep.count; i++) { const s = rep.itemAt(i); if (s?.place && !s.modelData.leaving && at >= s.rest && at <= s.rest + s.size) return s } return null }
    function places() {
        const out = [];
        for (let i = 0; i < rep.count; i++) {
            const s = rep.itemAt(i);
            if (!s || !s.visible || !s.place || s.modelData.leaving) continue;
            const a = s.mapToItem(null, 0, 0), p = host.toDesktop(a.x, a.y);
            out.push({ id: s.me.id, kind: s.kind, x: Math.round(p.x), y: Math.round(p.y), width: Math.round(s.width), height: Math.round(s.height) });
        }
        return out;
    }
    readonly property var islandSlot: { for (let i = 0; i < rep.count; i++) { const s = rep.itemAt(i); if (s?.kind === "island" && s.grown > 0 && s.place) return s } return null }

    Repeater { // frames around groups
        model: ScriptModel { objectProp: "key"; values: root.plan.runs }
        Item {
            id: run
            required property var modelData
            property real from: modelData.from
            property real to: modelData.to
            Behavior on from { enabled: root.settled && !root.moving; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
            Behavior on to { enabled: root.settled && !root.moving; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
            readonly property real a: root.project(from)
            readonly property real b: root.project(to)
            x: root.vertical ? 4 : a; y: root.vertical ? a : 4
            width: root.vertical ? parent.width - 8 : Math.max(0, b - a)
            height: root.vertical ? Math.max(0, b - a) : parent.height - 8
            Holo { anchors.fill: parent; cut: Math.min(8, root.host.opt("cut")); glow: 0.12; grid: 0; body: 0.5; radius: 10; tone: root.host.tone; flat: !root.vertical; open: 0; shown: Ui.awake }
        }
    }
    property var hits: [] // what can be touched outside of the panel, while it grows
    Repeater {
        id: rep
        model: ScriptModel { objectProp: "key"; values: root.slots }
        onItemAdded: (_, item) => { if (item.hit) root.hits = [...root.hits, item.hit] }
        onItemRemoved: (_, item) => root.hits = root.hits.filter(h => h !== item.hit)
        Slot { strip: root }
    }
    Rectangle { // here it would go
        readonly property real at: {
            let index = 0;
            for (let i = 0; i < rep.count; i++) { const s = rep.itemAt(i); if (!s || s.modelData.leaving || s.held) continue; if (index === root.lastHole) return s.rest - root.gap / 2 - root.holeSize / 2; index++ }
            return root.plan.total - root.host.pad - root.holeSize / 2;
        }
        visible: root.holeSize > 2
        opacity: root.holeSize / 44
        x: root.vertical ? 5 : at - 1; y: root.vertical ? at - 1 : 5
        width: root.vertical ? parent.width - 10 : 2; height: root.vertical ? 2 : parent.height - 10
        color: Theme.amber
    }
}
