pragma Singleton

import qs.core
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Singleton {
    id: root

    // Some clients report the executable or only the last part of a desktop
    // ID. Index unique aliases once when the application database changes.
    readonly property var aliases: {
        const found = new Map()
        for (const entry of DesktopEntries.applications.values) {
            const command = (entry.command[0] ?? "").split("/").pop()
            const suffix = entry.id.split(".").pop()
            for (const alias of [command, suffix]) {
                const key = alias.toLowerCase()
                if (key) found.set(key, found.has(key) && found.get(key) !== entry.id ? null : entry.id)
            }
        }
        return found
    }

    function canonicalId(appId) {
        const id = (appId ?? "").trim().replace(/\.desktop$/i, "")
        if (!id || id.toUpperCase() === "SEPARATOR") return ""
        const alias = root.aliases.get(id.toLowerCase())
        // Quickshell checks exact IDs and StartupWMClass before our aliases.
        return DesktopEntries.heuristicLookup(id)?.id ?? alias ?? id
    }

    /// Known IDs out of a list, each once.
    function clean(list) {
        const unique = new Map()
        for (const raw of list) {
            const id = root.canonicalId(raw)
            if (id && !unique.has(id.toLowerCase())) unique.set(id.toLowerCase(), id)
        }
        return Array.from(unique.values())
    }

    // Those that every strip shows unless it has a list of its own.
    readonly property var pins: root.clean(Config.options.dock.pinnedApps)
    function setPins(list) { Config.options.dock.pinnedApps = list }

    function indexIn(list, appId) {
        const key = root.canonicalId(appId).toLowerCase()
        return list.findIndex(id => id.toLowerCase() === key)
    }
    function pinIndex(appId) { return root.indexIn(root.pins, appId) }
    function isPinned(appId) { return root.pinIndex(appId) >= 0 }
    function toggled(list, appId) {
        const id = root.canonicalId(appId)
        if (!id) return list
        const i = root.indexIn(list, id)
        return i < 0 ? [...list, id] : list.filter((_, n) => n !== i)
    }
    function togglePin(appId) { root.setPins(root.toggled(root.pins, appId)) }

    function launch(entry) {
        if (entry.runInTerminal)
            Quickshell.execDetached({ command: [Settings.o.terminal, "-e", ...entry.command], workingDirectory: entry.workingDirectory })
        else entry.execute()
    }

    /// Opens files with an app: all at once where it takes several.
    function openWith(entry, urls) {
        const files = urls.map(u => String(u)).map(u => u.startsWith("file://") ? decodeURIComponent(u.slice(7)) : u)
        const start = some => {
            const command = Array.from(entry.command)
            // Flatpak hands over only what stands between these two.
            const end = command.includes("@@u") || command.filter(w => w === "@@").length > 1 ? command.lastIndexOf("@@") : -1
            command.splice(end < 0 ? command.length : end, 0, ...some)
            Quickshell.execDetached({ command: entry.runInTerminal ? [Settings.o.terminal, "-e", ...command] : command, workingDirectory: entry.workingDirectory })
        }
        if (/%[fu]/.test(entry.execString) && !/%[FU]/.test(entry.execString)) files.forEach(f => start([f]))
        else start(files)
    }

    // ---- windows ----

    // A number for each window, as long as it is open: something to know it by.
    // One plain object: counting up inside a binding must not wake that binding.
    readonly property var book: ({ numbers: new Map(), last: 0 })
    function keyOf(window) {
        const book = root.book
        if (!book.numbers.has(window)) book.numbers.set(window, ++book.last)
        return book.numbers.get(window)
    }
    Connections {
        target: ToplevelManager.toplevels
        function onValuesChanged() {
            const open = ToplevelManager.toplevels.values, numbers = root.book.numbers
            for (const w of Array.from(numbers.keys())) if (!open.includes(w)) { delete root.cameFrom[numbers.get(w)]; numbers.delete(w) }
        }
    }

    // Hyprland cannot minimise. A window put away waits on a workspace of its
    // own that nothing shows. Its name says so, also after the shell restarts.
    readonly property string attic: "special:minimised"
    property var cameFrom: ({}) // by number: where it was, for strips that only show one place
    function clientOf(window) { return HyprlandData.windowByAddress["0x" + window?.HyprlandToplevel?.address] ?? null }
    function screenOf(client) { return HyprlandData.monitors.find(m => m.id === client?.monitor)?.name ?? "" }
    function isAway(window) { return root.clientOf(window)?.workspace.name === root.attic }
    function dispatchTo(window, what) {
        const address = window?.HyprlandToplevel?.address
        if (address) Hyprland.dispatch(what.replace("$w", `window = "address:0x${address}"`))
        return !!address
    }
    function putAway(window) {
        const client = root.clientOf(window)
        if (client) root.cameFrom = Object.assign({}, root.cameFrom, { [root.keyOf(window)]: { workspace: client.workspace.id, screen: root.screenOf(client) } })
        root.dispatchTo(window, `hl.dsp.window.move({ workspace = "${root.attic}", follow = false, $w })`)
    }
    /// Shows a window, and brings one that was put away to where the user is.
    function show(window, screenName) {
        if (!root.isAway(window)) { window.activate(); return }
        const monitor = Hyprland.monitors.values.find(m => m.name === screenName) ?? Hyprland.focusedMonitor
        root.dispatchTo(window, `hl.dsp.window.move({ workspace = ${monitor?.activeWorkspace?.id ?? 1}, follow = true, $w })`)
        root.dispatchTo(window, "hl.dsp.focus({ $w })")
    }
    function moveTo(window, workspace) { root.dispatchTo(window, `hl.dsp.window.move({ workspace = ${workspace}, follow = false, $w })`) }
    function placeOf(window) {
        if (root.isAway(window)) return root.cameFrom[root.keyOf(window)] ?? null
        const client = root.clientOf(window)
        return client ? { workspace: client.workspace.id, screen: root.screenOf(client) } : null
    }

    // How many notices each app has, by the name it signs with.
    readonly property var news: {
        const count = {}
        for (const n of Notifications.list) {
            const name = (n.appName ?? "").toLowerCase()
            if (name) count[name] = (count[name] ?? 0) + 1
        }
        return count
    }
    function newsOf(appId, entry) {
        const id = appId.toLowerCase().split(".").pop(), name = (entry?.name ?? id).toLowerCase()
        return (root.news[name] ?? 0) + (id !== name ? root.news[id] ?? 0 : 0)
    }

    readonly property var ignored: {
        const patterns = []
        for (const pattern of Config.options.dock.ignoredAppRegexes) {
            if (!pattern.trim()) continue
            try { patterns.push(new RegExp(pattern, "i")) }
            catch (e) { console.warn("Dock skipped invalid app filter", pattern) }
        }
        return patterns
    }

    /// Apps with their windows: the given pins first, then the others in the
    /// order they were opened. `fits` says which windows count.
    function gather(pins, fits) {
        const groups = new Map()
        for (const id of pins)
            groups.set(id.toLowerCase(), { appId: id, pinned: true, toplevels: [] })
        for (const window of ToplevelManager.toplevels.values) {
            if (!window || root.ignored.some(re => re.test(window.appId)) || (fits && !fits(window))) continue
            const id = root.canonicalId(window.appId)
            if (!id) continue
            const key = id.toLowerCase()
            if (!groups.has(key))
                groups.set(key, { appId: id, pinned: false, toplevels: [] })
            groups.get(key).toplevels.push(window)
        }
        return Array.from(groups.values())
    }
    readonly property var apps: root.gather(root.pins, null)
}
