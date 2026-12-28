pragma Singleton

import qs.core
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Wayland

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

    readonly property var pins: {
        const unique = new Map()
        for (const raw of Config.options.dock.pinnedApps) {
            const id = root.canonicalId(raw)
            if (id && !unique.has(id.toLowerCase())) unique.set(id.toLowerCase(), id)
        }
        return Array.from(unique.values())
    }

    function pinIndex(appId) {
        const key = root.canonicalId(appId).toLowerCase()
        return root.pins.findIndex(id => id.toLowerCase() === key)
    }

    function isPinned(appId) {
        return root.pinIndex(appId) >= 0
    }

    function togglePin(appId) {
        const id = root.canonicalId(appId)
        if (!id) return
        const i = root.pinIndex(id)
        const next = root.pins.slice()
        if (i < 0) next.push(id)
        else next.splice(i, 1)
        Config.options.dock.pinnedApps = next
    }

    function launch(entry) {
        if (entry.runInTerminal)
            Quickshell.execDetached({ command: [Settings.o.terminal, "-e", ...entry.command], workingDirectory: entry.workingDirectory })
        else entry.execute()
    }

    function movePin(appId, delta) {
        if (!Number.isInteger(delta) || !delta) return
        const i = root.pinIndex(appId)
        if (i < 0 || i + delta < 0 || i + delta >= root.pins.length) return
        const next = root.pins.slice()
        next.splice(i + delta, 0, next.splice(i, 1)[0])
        Config.options.dock.pinnedApps = next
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

    readonly property list<var> apps: {
        const groups = new Map()
        for (const id of root.pins)
            groups.set(id.toLowerCase(), { appId: id, pinned: true, toplevels: [] })
        for (const window of ToplevelManager.toplevels.values) {
            if (root.ignored.some(re => re.test(window.appId))) continue
            const id = root.canonicalId(window.appId)
            if (!id) continue
            const key = id.toLowerCase()
            if (!groups.has(key))
                groups.set(key, { appId: id, pinned: false, toplevels: [] })
            groups.get(key).toplevels.push(window)
        }
        return Array.from(groups.values())
    }
}
