pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The desktop, the game overlay and its compact panel share one layout.
Singleton {
    id: root
    readonly property string config: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/furarchy"
    property var list: []
    property var types: ({})
    property bool editing: false
    property string picked: ""
    property string problem: ""
    property bool catalogReady: false
    signal created(string id, string screenName)
    property string added: ""
    property var saved: []
    onEditingChanged: { picked = ""; if (editing) learn() }
    function hint(message) { problem = message; clear.restart() }
    function report(message) { hint(message); console.warn("widgets:", message) }
    Timer { id: clear; interval: 5500; onTriggered: root.problem = "" }

    // Optimistic changes are coalesced by instance and key. Flush before
    // structural edits so "adjust, then copy" copies the adjusted version.
    property var pending: ({})
    property var queue: []
    property bool writing: false
    readonly property var plain: ["x", "y", "scale", "turn", "tilt", "lean", "opacity", "tone", "back", "screen", "locked", "spot", "pin", "through", "away"]
    function set(id, key, value) { setMany([[id, key, value]]) }
    function setMany(changes) {
        const patch = Object.create(null)
        for (const [id, key, value] of changes) {
            if (value === undefined) continue
            if (!patch[id]) patch[id] = Object.create(null)
            patch[id][key] = value
        }
        // One model update for a complete drag or Tidy command.
        const now = list.map(w => {
            if (!patch[w.id]) return w
            const item = Object.assign({}, w)
            for (const key of Object.keys(patch[w.id])) {
                const value = patch[w.id][key]
                pending[JSON.stringify([w.id, key])] = [w.id, key, JSON.stringify(value)]
                if (plain.includes(key)) item[key] = value
                else item.set = Object.assign({}, item.set, { [key]: value })
            }
            return item
        })
        if (Object.keys(pending).length) { send.restart(); list = now }
    }
    function place(id, x, y, scale) {
        setMany([[id, "x", +x.toFixed(4)], [id, "y", +y.toFixed(4)], [id, "scale", +scale.toFixed(3)]])
    }
    function run(args) {
        send.stop()
        const batch = Object.values(pending)
        pending = ({})
        if (batch.length) queue.push(["change", ...[].concat(...batch)])
        if (args) queue.push(args.map(String))
        next()
    }
    function next() {
        if (writing) return
        if (!queue.length) { settle.restart(); return }
        writing = true
        writer.command = ["den", "widget", ...queue.shift()]
        writer.running = true
    }
    Timer { id: send; interval: 180; onTriggered: root.run() }
    Process {
        id: writer
        stdout: StdioCollector { id: result }
        stderr: StdioCollector { id: errors }
        onExited: code => {
            if (code !== 0) {
                root.report(errors.text.trim() || "Could not save the widget layout")
                if (!send.running && !root.queue.length) root.list = root.saved
            } else if (["add", "copy"].includes(command[2])) root.added = result.text.trim()
            root.writing = false
            Qt.callLater(root.next)
        }
    }

    // Keep one watch per user file even with many copies on different screens.
    // A change of URL bypasses the engine's compiled component cache.
    property var revisions: ({})
    function refresh(name) {
        const next = Object.assign({}, revisions)
        for (const t of Object.values(types))
            if (!name || t.name === name) next[t.name] = (next[t.name] ?? 0) + 1
        revisions = next
        learn()
    }
    function learn() { scan.restart() }
    Timer { id: scan; interval: 100; onTriggered: { if (lister.running) restart(); else lister.running = true } }
    IpcHandler { target: "widgets"; function refresh(): void { root.refresh() } }
    Process {
        id: lister
        running: true
        command: ["den", "widget", "types", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const t = Object.create(null)
                    for (const k of JSON.parse(text)) t[k.name] = k
                    if (JSON.stringify(t) !== JSON.stringify(root.types)) root.types = t
                    root.catalogReady = true
                } catch (e) { root.report("Could not read the widget catalog. " + e) }
            }
        }
    }
    Instantiator {
        model: ScriptModel { objectProp: "folder"; values: Object.values(root.types).filter(t => t.own) }
        QtObject {
            id: user
            required property var modelData
            property FileView source: FileView {
                path: user.modelData.folder + "/Widget.qml"
                watchChanges: true; printErrors: false
                onFileChanged: { root.refresh(user.modelData.name); reload() }
            }
            property FileView manifest: FileView {
                path: user.modelData.folder + "/widget.json"
                watchChanges: true; printErrors: false
                onFileChanged: { root.learn(); reload() }
            }
        }
    }

    // Editors may truncate and refill the file separately. Accept complete,
    // unambiguous layouts only. Fill in the same defaults as Den for old files.
    function decode(text) {
        const items = JSON.parse(text)
        const ids = new Set()
        if (!Array.isArray(items)) throw Error("expected an array")
        return items.map(item => {
            if (typeof item?.id !== "string" || !item.id.trim() || ids.has(item.id) || typeof item.kind !== "string" || !item.kind.trim())
                throw Error("each widget needs a unique id and a kind")
            ids.add(item.id)
            const w = Object.assign({ x: 0.5, y: 0.5, scale: 1, turn: 0, tilt: 0, lean: 0, opacity: 1, screen: "", locked: false,
                pin: false, through: false, away: false, back: "none", spot: "free", tone: "accent", set: {} }, item)
            const within = (n, a, b) => typeof n === "number" && n >= a && n <= b
            if (!within(w.x, 0, 1) || !within(w.y, 0, 1) || !within(w.scale, 0.3, 4) || !within(w.opacity, 0.1, 1)
                || !within(w.turn, -180, 180) || !within(w.tilt, -60, 60) || !within(w.lean, -60, 60)
                || ![w.screen, w.tone, w.spot, w.back].every(s => typeof s === "string")
                || ![w.pin, w.through, w.away, w.locked].every(b => typeof b === "boolean")
                || !w.set || typeof w.set !== "object" || Array.isArray(w.set)) throw Error("invalid values for " + w.id)
            return w
        })
    }
    Timer { id: settle; interval: 50; onTriggered: layout.reload() }
    FileView {
        id: layout
        path: root.config + "/widgets.json"
        watchChanges: true; printErrors: false
        onFileChanged: settle.restart()
        onLoaded: {
            if (send.running || root.writing || root.queue.length) return
            try {
                const now = root.decode(text())
                root.saved = now
                if (JSON.stringify(now) !== JSON.stringify(root.list)) {
                    root.list = now
                    if (now.some(w => !root.types[w.kind])) root.learn()
                    if (root.picked && !now.some(w => w.id === root.picked)) root.picked = ""
                }
                if (root.added) {
                    const newWidget = now.find(w => w.id === root.added)
                    root.added = ""
                    if (newWidget) {
                        if (root.editing && newWidget.screen !== "gamebar") root.picked = newWidget.id
                        root.created(newWidget.id, newWidget.screen)
                    }
                }
            } catch (e) { root.report("widgets.json · " + e) }
        }
    }
}
