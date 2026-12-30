pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.widgets
import "Made.js" as Made

// Options that are not in the catalog, as they belong to one part: those of the
// widget it shows, and those the maker of a part offers. And the parts that are
// kept under a name, by the user or by the shell. See docs/PANELS.md.
Singleton {
    id: root
    readonly property string mark: "own."
    readonly property string folder: Widgets.config + "/parts"

    /// As in the catalog, with keys as they are in the part's `set`.
    function options(part) {
        const all = part?.kind === "widget" ? Widgets.types[part.set.widget]?.options : part?.kind === "made" ? part.set.offers : null
        return Array.from(all ?? []).filter(o => o && typeof o.key === "string").map(o => Object.assign({}, o, { key: mark + o.key }, o.when ? { when: [mark + o.when[0], o.when[1]] } : {}))
    }
    function value(part, key) { return part?.set[key] ?? options(part).find(o => o.key === key)?.default }
    /// What people call it: its widget, or the name it is kept under. "" for others.
    function title(part) {
        if (part?.kind === "widget") return Widgets.types[part.set.widget]?.title ?? ""
        return part?.kind === "made" && part.set.saved ? saved.find(m => m.name === part.set.saved)?.title ?? "" : ""
    }
    /// What can be added besides the kinds, for the search.
    readonly property var more: [
        ...Object.values(Widgets.types).filter(t => !t.broken).map(t => ({ title: t.title, words: ["widget", t.name, t.help, t.category, ...Array.from(t.keywords ?? [])].join(" "), about: t.help || "A widget", symbol: t.symbol || "widgets", kind: "widget", set: { widget: t.name } })),
        ...saved.filter(m => !m.broken).map(m => ({ title: m.title, words: "own made part " + m.name + " " + m.help, about: m.help || "A part of your own", symbol: m.symbol || "construction", kind: "made", set: m.placed }))]
    /// The default is not written down.
    function set(id, key, value) {
        const part = Panels.part(id)
        const usual = options(part).find(o => o.key === key)?.default
        Panels.setPart(id, key, JSON.stringify(value) === JSON.stringify(usual) ? undefined : value)
    }
    /// The options of one that is chosen anew are others.
    function wear(id, widget) {
        Panels.change("Widget", l => {
            const at = Panels.where(l, id)
            if (!at) return false
            const q = at[0].parts[at[1]]
            for (const k of Object.keys(q.set)) if (k.startsWith(mark)) delete q.set[k]
            q.set.widget = widget
        })
    }

    // ---- pieces ----

    readonly property var pieceKinds: { const m = {}; for (const k of Panels.catalog.pieces ?? []) m[k.name] = k; return m }
    readonly property var pieceDefaults: {
        const m = {}, all = Panels.defaults(Panels.catalog.piece ?? [])
        for (const k of Panels.catalog.pieces ?? []) m[k.name] = Object.assign({}, all, Panels.defaults(k.options))
        return m
    }
    readonly property var sources: { const m = {}; for (const s of Panels.catalog.sources ?? []) m[s.name] = s.title; return m }
    function piece(p, key) { return p?.[key] ?? pieceDefaults[p?.kind]?.[key] }
    function isSource(part, name) { return name === "out" || name.startsWith("out.") || sources[name] !== undefined || (name.startsWith(mark) && options(part).some(o => o.key === name)) }
    function trouble(part, key, text) { return Made.trouble(key, text, name => isSource(part, name)) }
    function commands(set) { return Made.commands(set ?? {}) }

    // ---- kept ones ----

    property var saved: []
    property bool known: false
    function learn() { if (lister.running) again.restart(); else lister.running = true }
    Timer { id: again; interval: 200; onTriggered: root.learn() }
    readonly property bool editing: Panels.editing
    onEditingChanged: if (editing) learn()
    Process {
        id: lister
        command: ["den", "panel", "own", "--json"]
        stdout: StdioCollector { onStreamFinished: { try { const all = JSON.parse(text); if (JSON.stringify(all) !== JSON.stringify(root.saved)) root.saved = all; root.known = true } catch (e) { console.warn("den panel own:", e) } } }
    }
    signal kept(string id, string name)
    /// Once Den has the part as it is now.
    function keep(id, title) { Panels.save(); job = { words: ["save", id, title], id: id }; when.restart() }
    function forget(name) { job = { words: ["forget", name] }; when.restart() }
    property var job: null
    Timer { id: when; interval: 60; repeat: true; onTriggered: { if (Panels.busy() || worker.running) return; stop(); worker.id = root.job.id ?? ""; worker.command = ["den", "panel", ...root.job.words]; worker.running = true } }
    Process {
        id: worker
        property string id: ""
        stdout: StdioCollector { id: said }
        stderr: StdioCollector { id: errors }
        onExited: code => {
            if (code !== 0) return Panels.complain(errors.text.trim().replace(/^den: /, "") || "That could not be kept")
            if (id) root.kept(id, said.text.trim())
            root.learn()
        }
    }
    IpcHandler { target: "panelParts"; function reload(): void { root.learn() } }
    /// Where a picture of a kept part lies; "" for none.
    function picture(part, file) {
        if (!file) return ""
        const home = Quickshell.env("HOME")
        let at = file.startsWith("~/") ? home + file.slice(1) : file
        if (!at.startsWith("/")) {
            const name = String(part.set.saved ?? "")
            if (!/^[a-z0-9-]+$/.test(name) || at.split("/").includes("..")) return ""
            const it = saved.find(m => m.name === name)
            at = (it && !it.own ? Quickshell.shellPath("panel/made") : folder) + "/" + name + "/" + at
        }
        return "file://" + at.split("/").map(encodeURIComponent).join("/")
    }
}
