pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.menu
import qs.panel

// What the pieces of the edit mode share: where things are on the desktop, what
// is pointed at, what a search finds, and what the keys do.
Singleton {
    id: root
    readonly property real wide: 344 // the drawer
    property var frames: ({}) // by panel@screen: the Frame over it
    property var hovered: null // { id, key, screen, box }: the handle under the pointer
    property var spot: null // { id, x, y }: the middle of the picked part on its screen
    property string over: "" // the part under the pointer now
    property bool barHovered: false // the pointer went on to what belongs to it
    property var carried: null // a whole panel: { panel, from, screen, edge, align }
    property string lit: "" // an option that was looked for
    property string litOf: "" // and whose it is
    signal find(string text) // go to the search field, with this typed
    signal leaveField()
    signal enterCard() // Enter: into the list of pieces

    readonly property string viewKey: Panels.editPanel + "@" + Panels.editScreen
    readonly property var frame: frames[viewKey] ?? null
    readonly property var panel: Panels.panel(Panels.editPanel)
    readonly property var part: Panels.picked ? Panels.part(Panels.picked) : null
    readonly property bool rightSide: panel ? Panels.panelOpt(panel, "edge") === "left" : false

    function enlist(key, item) { frames = Object.assign({}, frames, { [key]: item }) }
    function leave(key, item) {
        if (frames[key] !== item) return
        const all = Object.assign({}, frames)
        delete all[key]
        frames = all
    }

    // ---- places ----

    property var stages: [] // what each screen shows of the edit mode
    IpcHandler {
        target: "panelEdit"
        /// Where what can be used is, for tests: by name, in pixels of the desktop.
        function places(): string {
            const out = {}
            function walk(item, screen) {
                if (!item.visible || item.opacity === 0) return
                if (item.objectName) { const p = item.mapToItem(null, 0, 0); out[item.objectName] = { x: Math.round(screen.x + p.x), y: Math.round(screen.y + p.y), width: Math.round(item.width), height: Math.round(item.height) } }
                for (const child of Array.from(item.children)) walk(child, screen)
            }
            for (const s of root.stages) walk(s.item, s.screen)
            return JSON.stringify(out)
        }
        /// As a button of a controller would.
        function pad(what: string): void { root.pad(what) }
        function state(): string { return JSON.stringify({ editing: Panels.editing, panel: Panels.editPanel, screen: Panels.editScreen, picked: Panels.picked, lit: root.lit, problem: Panels.problem }) }
        function find(words: string): string { return JSON.stringify(root.search(words).map(r => [r.label, r.about])) }
    }

    /// The handles in a panel come before the panel itself.
    property var handles: []
    function handleAt(host, item, p) { return handles.some(h => h.host === host && h.contains(h.mapFromItem(item, p.x, p.y))) }
    /// A point of an item in a panel, on the whole desktop.
    function desk(host, item, x, y) {
        const p = item.mapToItem(null, x, y)
        return host.toDesktop(p.x, p.y)
    }
    function screenAt(x, y) {
        const all = Array.from(Quickshell.screens)
        const off = s => Math.hypot(Math.max(s.x - x, 0, x - s.x - s.width + 1), Math.max(s.y - y, 0, y - s.y - s.height + 1))
        return all.sort((a, b) => off(a) - off(b))[0]
    }
    function screensOf(id) { return Panels.screensFor(id) }
    /// What a panel hides of the drawer's side of a screen.
    function inset(screen, edge) {
        let most = Panels.reach(screen, edge)
        for (const key of Object.keys(Panels.views)) {
            const v = Panels.views[key]
            if (v && v.screenName === screen && v.edge === edge && v.opt("fit") === "fill") most = Math.max(most, v.depth)
            if (v?.inner && v.screenName === screen && v.edge === edge && v.shown) most = Math.max(most, v.inset) // an open drawer
        }
        return most
    }

    /// The panels, each followed by what is in its drawers.
    function tree(l, of) {
        const out = []
        for (const p of l.panels) if (of ? of.includes(p.within) : !p.within) out.push(p.id, ...(p.parts.length ? tree(l, p.parts.map(q => q.id)) : []))
        return out
    }

    // ---- what is edited ----

    function choose(id, screen) {
        lit = ""
        const on = screensOf(id)
        const name = screen || (on.includes(Panels.editScreen) ? Panels.editScreen : on[0] ?? Panels.editScreen)
        if (Panels.picked && Panels.home(Panels.picked) !== id) Panels.picked = ""
        Panels.editPanel = id
        Panels.editScreen = name
    }
    function pick(id, screen) {
        if (!id) return Panels.picked = ""
        choose(Panels.home(id), screen)
        Panels.picked = id
    }
    function drop(id) { // Panels.problem says why not
        const mine = id === Panels.picked, whole = !!Panels.panel(id)
        const parts = !whole ? Panels.panel(Panels.home(id))?.parts ?? [] : []
        const i = parts.findIndex(p => p.id === id)
        const next = (parts[i + 1] ?? parts[i - 1])?.id ?? ""
        hovered = null
        if (!(whole ? Panels.removePanel(id) : Panels.removePart(id))) return Sounds.play("off")
        if (mine) Panels.picked = next
        if (whole && id === Panels.editPanel) { const left = Panels.layout.panels[0]; if (left) choose(left.id, "") }
    }
    function copy(id) {
        if (Panels.panel(id)) { const it = Panels.copyPanel(id); if (it) Qt.callLater(choose, it, "") }
        else { const it = Panels.copyPart(id); if (it) Panels.picked = it }
    }
    /// Beside the picked part, or at the end.
    function add(kind, set) {
        if (!panel) return
        const at = part && Panels.home(part.id) === panel.id ? panel.parts.findIndex(p => p.id === part.id) + 1 : -1
        const id = Panels.addPart(panel.id, kind, at, set ?? {})
        if (id) Panels.picked = id
        return id
    }
    function show(of, key) { lit = ""; litOf = of; lit = key; fade.restart() }
    Timer { id: fade; interval: 4000; onTriggered: root.lit = "" }

    // ---- ready-made panels ----

    readonly property var presets: [
        { name: "Bar", symbol: "toolbar", edges: ["top", "bottom"], set: { design: "hug" }, parts: ["left", "title", "space", ["workspaces", { frame: "alone" }], "space", "tray", "clock", "right"] },
        { name: "Dock", symbol: "dock_to_bottom", edges: ["bottom", "left", "right"], set: { fit: "content", design: "floating", adapt: true, hide: "dodge", icon: 44, thick: 62, magnify: 0.45, spotlight: true, trace: false, gap: 0, pad: 9 }, parts: ["start", ["line", { style: "slice" }], "apps"] },
        { name: "Taskbar", symbol: "call_to_action", edges: ["bottom", "top"], set: { design: "plain", thick: 48, icon: 32 }, parts: ["start", ["apps", { group: "window", titles: true }], "space", "tray", "clock"] },
        { name: "Side meters", symbol: "speed", edges: ["right", "left"], set: { fit: "content", design: "floating", thick: 60, gap: 8 }, parts: ["cpu", "memory", "gpu", "heat", "disk"].map(m => ["meter", { metric: m }]) },
        { name: "Empty", symbol: "check_box_outline_blank", edges: ["bottom", "top", "left", "right"], set: {}, parts: [] }
    ]
    function make(preset) {
        const screen = Panels.editScreen
        const taken = Object.values(Panels.views).filter(v => v && v.screenName === screen).map(v => v.edge)
        const edge = preset.edges.find(e => !taken.includes(e)) ?? ["top", "bottom", "left", "right"].find(e => !taken.includes(e)) ?? preset.edges[0]
        const id = Panels.addPanel(preset.name, Object.assign({}, preset.set, { edge: edge }), JSON.parse(JSON.stringify(preset.parts))) // plain lists again
        if (!id) return
        Panels.setScreens(id, [screen])
        Panels.picked = ""
        choose(id, screen)
    }

    // ---- moving a whole panel ----

    function carry(host, x, y) {
        if (host.inner) return // it goes where its drawer goes
        const s = screenAt(x, y), u = (x - s.x) / s.width, v = (y - s.y) / s.height
        const edge = [["top", v], ["bottom", 1 - v], ["left", u], ["right", 1 - u]].sort((a, b) => a[1] - b[1])[0][0]
        const along = edge === "top" || edge === "bottom" ? u : v
        const align = host.opt("fit") === "fill" ? "" : along < 0.33 ? "start" : along > 0.67 ? "end" : "center"
        carried = { panel: host.pid, from: host.screenName, screen: s.name, edge: edge, align: align, thick: host.depth }
    }
    function settle() {
        const c = carried
        carried = null
        if (!c) return
        const p = Panels.panel(c.panel), on = screensOf(c.panel)
        if (!p) return
        if (Panels.panelOpt(p, "edge") !== c.edge) Panels.setPanel(c.panel, "edge", c.edge)
        if (c.align && Panels.panelOpt(p, "align") !== c.align) { Panels.setPanel(c.panel, "align", c.align); Panels.setPanel(c.panel, "shift", 0) }
        // One that is there already stays where it is.
        if (!on.includes(c.screen)) Panels.setScreens(c.panel, on.map(n => n === c.from ? c.screen : n))
        Panels.editPanel = c.panel
        Panels.editScreen = c.screen
    }

    // ---- the search ----

    property var cities: []
    FileView {
        path: "/usr/share/zoneinfo/zone1970.tab"
        printErrors: false
        onLoaded: root.cities = text().split("\n").filter(l => l && l[0] !== "#").map(l => l.split("\t")[2]).filter(Boolean)
    }
    readonly property var edgeWords: ({ top: "Top", bottom: "Bottom", left: "Left", right: "Right" })
    function name(part) {
        const k = Panels.kind(part.kind), same = Panels.panel(Panels.home(part.id))?.parts.filter(p => p.kind === part.kind) ?? []
        const own = Own.title(part)
        if (own) return own
        return (k?.title ?? part.kind) + (same.length > 1 ? " " + (same.findIndex(p => p.id === part.id) + 1) : "")
    }
    /// What there is for these words: { label, about, symbol, run }, best first.
    function search(text) {
        const typed = text.toLowerCase().trim()
        if (!typed || !Panels.catalog) return []
        const number = typed.match(/(?:^|\s)(-?\d+(?:\.\d+)?)\s*(?:px|%)?$/)
        const split = t => t.split(/\s+/).filter(Boolean)
        const words = split(typed), rest = number ? split(typed.slice(0, number.index)) : words
        const out = []
        // More for a word in the name than for one in what is said about it.
        function rank(list, name, more) {
            const n = name.toLowerCase(), all = (name + " " + more).toLowerCase()
            if (!list.length || !list.every(w => all.includes(w))) return 0
            return 1 + list.reduce((s, w) => s + (n === w ? 6 : n.startsWith(w) ? 4 : n.includes(" " + w) ? 3 : n.includes(w) ? 2 : 0), 0)
        }
        const put = (score, label, about, symbol, run) => { if (score > 0) out.push({ key: label + "|" + about, score: score, label: label, about: about, symbol: symbol, run: run }) }

        for (const k of Panels.catalog.parts) {
            const known = rank(words, k.title, "add part " + [k.name, k.help, k.category, ...(k.keywords ?? [])].join(" "))
            put(known && known + 0.5, "Add " + k.title, k.help ?? "", k.symbol, () => add(k.name))
        }
        for (const m of Own.more) put(rank(words, m.title, "add " + m.words), "Add " + m.title, m.about, m.symbol, () => add(m.kind, JSON.parse(JSON.stringify(m.set))))
        const zoned = words.filter(w => !["clock", "time", "zone", "add", "in"].includes(w))
        if (zoned.length && zoned.join("").length > 2) for (const zone of cities) {
            const city = zone.split("/").pop().replace(/_/g, " ")
            if (zoned.every(w => city.toLowerCase().split(" ").some(c => c.startsWith(w)))) put(9, "Clock for " + city, zone, "schedule", () => add("clock", { zone: zone, label: city, date: false }))
        }
        for (const p of Panels.layout.panels) {
            const here = p.id === Panels.editPanel
            put(rank(words, p.name, "panel edit " + Panels.panelOpt(p, "edge")) + (here ? -0.5 : 0), p.name, "Edit this panel", "edit", () => { Panels.picked = ""; choose(p.id, "") })
            options(p.name, Panels.catalog.panel, o => Panels.panelOpt(p, o.key), here ? 1.5 : 0,
                (key, v) => { Panels.picked = ""; choose(p.id, ""); if (v !== undefined) Panels.setPanel(p.id, key, v); show(p.id, key) })
            for (const q of p.parts) {
                const k = Panels.kind(q.kind)
                if (!k) continue
                const mine = q.id === Panels.picked
                const go = (key, v) => { pick(q.id, ""); if (v !== undefined) Panels.setPart(q.id, key, v); if (key) show(q.id, key) }
                put(rank(words, name(q), "part configure " + p.name), name(q), "In " + p.name, k.symbol, () => go(""))
                options(name(q) + " · " + p.name, k.options, o => Panels.partOpt(q, o.key), mine ? 2 : here ? 0.6 : 0, go)
                if (mine) options(name(q) + " · " + p.name, Own.options(q), o => Own.value(q, o.key), 2, (key, v) => { if (v !== undefined) Own.set(q.id, key, v); show(q.id, key) })
                if (mine || words.length > 1) options(name(q) + " · " + p.name, Panels.catalog.part, o => Panels.partOpt(q, o.key), mine ? 1.8 : 0, go)
            }
        }
        function options(whose, list, now, more, go) {
            for (const o of list) {
                const value = now(o), of = (o.of ?? []).map(c => c[1]).join(" ")
                const extra = [whose, o.section ?? "", o.hint ?? "", o.key].join(" ")
                if (o.kind === "choice") {
                    for (const c of o.of) {
                        const s = rank(words, c[1], extra + " " + o.title)
                        // Also when only the choice's own word was typed.
                        if (s > 1 && c[0] !== value) put(s + more, `${o.title}: ${c[1]}`, whose, "tune", () => go(o.key, c[0]))
                    }
                }
                const s = rank(words, o.title, extra + " " + of)
                if (o.kind === "number" && number && rank(rest, o.title, extra) > 0) {
                    const v = Math.max(o.min, Math.min(o.max, o.min + Math.round((Number(number[1]) - o.min) / o.step) * o.step))
                    put(rank(rest, o.title, extra) + more + 1, `${o.title}: ${+v.toFixed(4)}${o.unit ? " " + o.unit : ""}`, whose, "straighten", () => go(o.key, +v.toFixed(4)))
                } else if (s > 0 && o.kind === "switch") put(s + more, `${o.title}: ${value ? "off" : "on"}`, whose, value ? "toggle_off" : "toggle_on", () => go(o.key, !value))
                else if (s > 0) put(s + more, o.title, whose, "tune", () => go(o.key))
            }
        }
        out.sort((a, b) => b.score - a.score)
        const seen = new Set()
        return out.filter(r => !seen.has(r.key) && seen.add(r.key)).slice(0, 24)
    }

    // ---- the keys ----

    function key(e) {
        const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier
        const parts = panel?.parts ?? [], i = parts.findIndex(p => p.id === Panels.picked)
        const upright = panel && ["left", "right"].includes(Panels.panelOpt(panel, "edge"))
        e.accepted = true
        if (e.key === Qt.Key_Escape) {
            if (Panels.drag) Panels.letGo()
            else if (carried) carried = null
            else if (Panels.picked) Panels.picked = ""
            else Panels.editing = false
        } else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
            const by = e.key === Qt.Key_Backtab || shift ? -1 : 1
            if (parts.length) Panels.picked = parts[i < 0 ? (by > 0 ? 0 : parts.length - 1) : (i + by + parts.length) % parts.length].id
        } else if (ctrl && e.key === Qt.Key_Z) shift ? Panels.redo() : Panels.undo()
        else if (ctrl && e.key === Qt.Key_Y) Panels.redo()
        else if (ctrl && e.key === Qt.Key_F) find("")
        else if (ctrl && e.key === Qt.Key_D) copy(Panels.picked || Panels.editPanel)
        else if (i >= 0 && e.key === (upright ? Qt.Key_Up : Qt.Key_Left)) Panels.stepPart(Panels.picked, -1)
        else if (i >= 0 && e.key === (upright ? Qt.Key_Down : Qt.Key_Right)) Panels.stepPart(Panels.picked, 1)
        else if (i >= 0 && (e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace)) drop(Panels.picked)
        else if (i >= 0 && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) enterCard()
        else if (!ctrl && !(e.modifiers & (Qt.AltModifier | Qt.MetaModifier)) && e.text && e.text.charCodeAt(0) > 32) find(e.text)
        else e.accepted = false
    }

    // ---- a controller ----

    property bool lifted: false // the picked part goes along with the cross
    function pad(what) {
        const parts = panel?.parts ?? [], i = parts.findIndex(p => p.id === Panels.picked)
        const upright = panel && ["left", "right"].includes(Panels.panelOpt(panel, "edge"))
        const by = { left: upright ? 0 : -1, right: upright ? 0 : 1, up: upright ? -1 : 0, down: upright ? 1 : 0 }[what]
        if (by) {
            if (lifted && i >= 0) Panels.stepPart(Panels.picked, by)
            else if (parts.length) Panels.picked = parts[i < 0 ? (by > 0 ? 0 : parts.length - 1) : (i + by + parts.length) % parts.length].id
        } else if (by === 0) { // across: to the other panels of this screen
            const all = Panels.layout.panels.filter(p => Panels.screensFor(p.id).includes(Panels.editScreen)), n = all.findIndex(p => p.id === Panels.editPanel)
            const to = all[(n + (["down", "right"].includes(what) ? 1 : -1) + all.length) % all.length]
            if (!to || to.id === Panels.editPanel) return
            if (lifted && i >= 0) { Panels.movePart(Panels.picked, to.id, -1); Panels.editPanel = to.id }
            else { Panels.picked = ""; Panels.editPanel = to.id; Panels.picked = to.parts[0]?.id ?? "" }
        } else if (what === "take") lifted = !lifted && i >= 0
        else if (what === "back") { if (lifted) lifted = false; else if (Panels.picked) Panels.picked = ""; else Panels.editing = false }
        else if (what === "copy") copy(Panels.picked || Panels.editPanel)
        else if (what === "remove" && i >= 0) { lifted = false; drop(Panels.picked) }
        else if (what === "previous") Panels.undo()
        else if (what === "next") Panels.redo()
        else if (what === "menu" || what === "edit") Panels.editing = false
        Sounds.play("hover")
    }
    Process {
        running: Panels.editing
        command: ["den", "pad", "all"]
        stdout: SplitParser { onRead: what => root.pad(what) }
    }

    Connections {
        target: Panels
        function onPickedChanged() { if (!Panels.picked) root.lifted = false }
        function onEditingChanged() { root.lifted = false; root.hovered = null; root.carried = null; root.lit = ""; root.barHovered = false }
    }
}
