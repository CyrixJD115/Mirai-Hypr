import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs
import qs.services as II

// Which apps and windows one strip of apps shows, and what can be done with
// them. How they are drawn is up to Apps.qml and Orbit.qml.
Item {
    id: root
    required property var host
    required property var me // the part; it may be null for an orbit without one
    visible: false
    function opt(key) { return me ? Panels.partOpt(me, key) : Panels.kind("apps")?.options.find(o => o.key === key)?.default }

    // ---- pins: shared by all strips, or this one's own ----

    readonly property string ownText: String(opt("own") ?? "").trim()
    readonly property bool hasOwn: ownText !== ""
    readonly property var savedPins: hasOwn ? II.TaskbarApps.clean(ownText.split(";")) : II.TaskbarApps.pins
    readonly property var pins: order ?? savedPins
    // ";" is a list of its own with nothing in it. Empty would be the shared one.
    function savePins(list) {
        if (hasOwn && me) Panels.setPart(me.id, "own", list.join(";") || ";")
        else II.TaskbarApps.setPins(list)
    }
    function isPinned(appId) { return II.TaskbarApps.indexIn(pins, appId) >= 0 }
    function togglePin(appId) { savePins(II.TaskbarApps.toggled(savedPins, appId)) }
    function pinAt(appId, index) {
        const id = II.TaskbarApps.canonicalId(appId)
        if (!id) return
        const list = savedPins.filter(p => p.toLowerCase() !== id.toLowerCase())
        list.splice(index < 0 ? list.length : index, 0, id)
        savePins(list)
    }

    // While one is dragged the others make room; saved when it is let go.
    property var order: null
    property string held: ""
    function grab(entry) { held = entry.appId; order = savedPins.slice() }
    function dragTo(index) { // among the pins; -1 is outside of them
        const others = order.filter(p => p.toLowerCase() !== held.toLowerCase())
        if (index < 0) { if (II.TaskbarApps.indexIn(savedPins, held) < 0) set(others); return }
        others.splice(index, 0, held)
        set(others)
        function set(list) { if (list.join(";") !== root.order.join(";")) root.order = list }
    }
    function release(keep) {
        const now = order
        const changed = keep && now && now.join(";") !== savedPins.join(";")
        if (changed) savePins(now)
        order = null; held = ""
    }

    // ---- what is shown ----

    readonly property int workspace: Hyprland.monitorFor(host.screen)?.activeWorkspace?.id ?? 0
    readonly property string from: opt("from") ?? "all"
    function fits(window) {
        if (from === "all") return true
        const place = II.TaskbarApps.placeOf(window)
        if (!place) return true
        return from === "screen" ? place.screen === host.screenName : place.workspace === workspace
    }
    readonly property bool showsPins: opt("pins") !== false
    readonly property var entries: {
        const only = opt("only"), group = opt("group"), out = []
        for (const app of II.TaskbarApps.gather(pins, from === "all" ? null : root.fits)) {
            const windows = app.toplevels, pinned = app.pinned && showsPins
            if (app.pinned ? only === "unpinned" : only === "pinned") continue
            if (!windows.length && !pinned) continue
            const id = app.appId.toLowerCase()
            const each = windows.length > 1 && (group === "window" || (group === "spread" && windows.some(w => w.activated)))
            if (!each) out.push({ key: group === "window" && !pinned ? "win:" + II.TaskbarApps.keyOf(windows[0]) : "app:" + id, appId: app.appId, pinned, windows })
            // The first keeps the app's place, so that only the others arrive.
            else windows.forEach((w, i) => out.push({ key: i || (group === "window" && !pinned) ? "win:" + II.TaskbarApps.keyOf(w) : "app:" + id, appId: app.appId, pinned, windows: [w] }))
        }
        return out
    }

    // ---- what is done with them ----

    function entryOf(appId) { return DesktopEntries.byId(appId) }
    function nameOf(entry) { return entryOf(entry.appId)?.name ?? entry.appId }
    function show(window) { II.TaskbarApps.show(window, host.screenName) }
    function cycle(windows, by) {
        if (!windows.length) return
        const now = windows.findIndex(w => w.activated)
        show(windows[now < 0 ? 0 : (now + by + windows.length) % windows.length])
    }
    function edit(part) { Panels.edit(host.pid, part && me ? me.id : "", host.screenName) }
    /// The rows of the menu. `launch` starts a new one.
    function rows(entry, launch) {
        const app = entryOf(entry.appId), windows = entry.windows, many = windows.length > 1
        const actions = Array.from(app?.actions ?? []).slice(0, 8).map(a => ({ label: a.name, glyph: "bolt", run: () => a.execute() }))
        const gone = windows.filter(w => II.TaskbarApps.isAway(w))
        const spaces = []
        for (let i = 1; i <= Math.max(10, workspace); i++) spaces.push({ label: "Workspace " + i, glyph: "grid_view", checked: windows.length === 1 && II.TaskbarApps.placeOf(windows[0])?.workspace === i, run: () => windows.forEach(w => II.TaskbarApps.moveTo(w, i)) })
        return [
            ...actions,
            ...(actions.length ? [{ line: true }] : []),
            ...(app ? [{ label: windows.length ? "Open another" : "Open", glyph: "add", run: launch }] : []),
            isPinned(entry.appId) ? { label: "Unpin", glyph: "keep_off", run: () => togglePin(entry.appId) } : { label: "Pin", glyph: "keep", run: () => togglePin(entry.appId) },
            ...(windows.length ? [
                { label: many ? "Move all to" : "Move to", glyph: "drive_file_move", sub: spaces },
                gone.length ? { label: gone.length > 1 ? "Bring them back" : "Bring it back", glyph: "visibility", run: () => gone.forEach(w => root.show(w)) }
                    : { label: many ? "Hide all" : "Hide", glyph: "visibility_off", run: () => windows.forEach(w => II.TaskbarApps.putAway(w)) },
                { label: many ? "Close all" : "Close", glyph: "close", danger: true, run: () => windows.forEach(w => w.close()) }
            ] : []),
            { line: true },
            ...(me ? [{ label: "Options of these apps", glyph: "tune", run: () => root.edit(true) }] : []),
            { label: "Edit panels", glyph: "dashboard_customize", run: () => root.edit(false) }
        ]
    }
}
