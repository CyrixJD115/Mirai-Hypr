import QtQuick
import qs.modules.common

// Card IDs are stable across moves and independent of their display labels.
QtObject {
    id: cards
    required property int page
    property string setting: "codexCards"
    readonly property bool codex: setting === "codexCards"
    readonly property bool zcode: setting === "zcodeCards"
    readonly property var titles: ["Overview", "Activity", "Models", "Health"]
    readonly property string key: keys[page]
    readonly property var defaults: ({
        overview: Object.assign({ allowance: "Account allowance" },
                                zcode ? { resets: "Reset cards" } : {},
                                { metrics: "Totals", trend: "Local token trend",
                                  defaults: "New chat defaults", pace: "Quota pace", context: "Context" }),
        activity: Object.assign({ daily: "Daily activity", hourly: "Hourly activity", projects: "Projects" },
                                codex ? { estimates: "Local estimates" } : {}),
        models: Object.assign(zcode ? { catalog: "Available GLM models" } : {},
                              { mix: "Model mix", samples: "Recent samples" }),
        health: Object.assign({ sessions: "Recent chats" }, codex ? { workspace: "Workspace" } : zcode ? { api: "Coding Plan API" } : {},
                              { sources: "Data sources" })
    })
    readonly property var keys: Object.keys(defaults)
    readonly property var labels: Object.assign({}, ...keys.map(k => defaults[k]))

    // JsonAdapter loads nested arrays as QVariantLists. Normalize once per
    // change, preserve the first valid placement, and return missing cards home.
    readonly property var pages: {
        const saved = JSON.parse(JSON.stringify(Config.options.sidebar[cards.setting] || {}))
        const unplaced = new Set(Object.keys(labels))
        const result = {}
        for (const k of keys) {
            const items = saved[k]
            const order = Array.isArray(items?.order) ? items.order.filter(id => unplaced.delete(id)) : []
            const hidden = Array.isArray(items?.hidden) ? items.hidden : []
            result[k] = {order, hidden: order.filter(id => hidden.includes(id))}
        }
        for (const k of keys) {
            for (const id of Object.keys(defaults[k]))
                if (unplaced.delete(id)) result[k].order.push(id)
        }
        return result
    }
    readonly property var order: pages[key].order
    readonly property var visibleCards: order.filter(id => shown(id))
    readonly property bool changed: !isDefault(key, pages[key])
    readonly property bool customized: keys.some(k => !isDefault(k, pages[k]))

    function shown(id) { return !pages[key].hidden.includes(id) }
    function isDefault(k, layout) {
        return !layout.hidden.length && layout.order.join(",") === Object.keys(defaults[k]).join(",")
    }
    function copy() { return JSON.parse(JSON.stringify(pages)) }
    function save(next) {
        for (const k of keys) if (isDefault(k, next[k])) delete next[k]
        Config.options.sidebar[cards.setting] = next
    }
    function toggle(id) {
        const next = copy()
        const hidden = next[key].hidden
        if (shown(id)) hidden.push(id)
        else hidden.splice(hidden.indexOf(id), 1)
        save(next)
    }
    function move(index, offset) {
        const next = copy()
        const list = next[key].order
        list.splice(index + offset, 0, list.splice(index, 1)[0])
        save(next)
    }
    function transfer(id, target) {
        const destination = keys[target]
        if (!destination || key === destination || !order.includes(id)) return
        const next = copy()
        next[key].order = next[key].order.filter(k => k !== id)
        next[key].hidden = next[key].hidden.filter(k => k !== id)
        next[destination].order.push(id)
        if (!shown(id)) next[destination].hidden.push(id)
        save(next)
    }
    function restore() {
        const next = copy()
        const home = Object.keys(defaults[key])
        for (const k of keys) {
            if (k === key) continue
            // Reclaim this page's native cards and return visitors to theirs.
            next[k].order = next[k].order.filter(id => !home.includes(id))
            next[k].hidden = next[k].hidden.filter(id => !home.includes(id))
            for (const id of order) {
                if (!Object.keys(defaults[k]).includes(id)) continue
                next[k].order.push(id)
                if (!shown(id)) next[k].hidden.push(id)
            }
        }
        next[key] = {order: home, hidden: []}
        save(next)
    }
    function restoreAll() { Config.options.sidebar[cards.setting] = ({}) }
}
