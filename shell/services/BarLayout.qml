pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common

// What is in the bar and in which order. One list with a "|" between the start,
// the middle and the end, so that a change is one change, also for Den. The two
// sidebar buttons are not in it: they stay, and only swap ends.
Singleton {
    id: root
    // `zone`: where it goes when the list does not have it. `key`: its switch.
    readonly property var parts: [
        { name: "codex", title: "Codex", icon: "data_usage", zone: 0, key: "showCodex" },
        { name: "claude", title: "Claude", icon: "data_usage", zone: 0, key: "showClaude" },
        { name: "zcode", title: "ZCode", icon: "data_usage", zone: 0, key: "showZCode" },
        { name: "title", title: "Window", icon: "web_asset", zone: 0, key: "showTitle", flat: true },
        { name: "buttons", title: "Buttons", icon: "apps", zone: 0, key: "showButtons", flat: true },
        { name: "resources", title: "Load", icon: "memory", zone: 1, key: "showResources" },
        { name: "media", title: "Song", icon: "music_note", zone: 1, key: "showMedia" },
        { name: "workspaces", title: "Workspaces", icon: "grid_view", zone: 1, key: "showWorkspaces" },
        { name: "clock", title: "Clock", icon: "schedule", zone: 1, key: "showClock" },
        { name: "battery", title: "Battery", icon: "battery_full", zone: 1, key: "showBattery" },
        { name: "weather", title: "Weather", icon: "partly_cloudy_day", zone: 2, key: "weather", flat: true },
        { name: "addons", title: "Add-ons", icon: "extension", zone: 2, key: "showAddons", flat: true },
        { name: "tray", title: "Tray", icon: "inbox", zone: 2, key: "showTray" },
        { name: "space", title: "Space", icon: "expand", zone: 0 },
        { name: "line", title: "Line", icon: "horizontal_rule", zone: 0 }
    ]
    readonly property var usual: ["codex", "claude", "zcode", "title", "space", "buttons", "|", "resources", "media", "workspaces", "clock", "battery", "|", "weather", "addons", "space2", "tray"]
    readonly property var bar: Config.options.bar
    readonly property bool swapped: bar.swapSides
    readonly property var zones: arrange(Array.from(bar.layout))

    property bool editing: false
    property string dragged: ""
    property var drop: null // { zone, before, at }
    property var content: null // of a bar, to ask it where its parts are

    /// "space2" is a second "space".
    function kind(name) { return name.replace(/\d+$/, "") }
    function find(name) { return parts.find(p => p.name === kind(name)) }

    function arrange(flat) {
        const out = [[], [], []], seen = [];
        let zone = 0;
        for (const name of flat) {
            if (name === "|") { zone = Math.min(2, zone + 1); continue }
            const p = find(name);
            if (!p || seen.includes(name) || (p.key && name !== p.name)) continue;
            seen.push(name);
            out[zone].push(name);
        }
        for (const p of parts) if (p.key && !seen.includes(p.name)) out[p.zone].push(p.name);
        return out;
    }

    function isOn(name) {
        const key = find(name)?.key;
        return !key || (key === "weather" ? bar.weather.enable : bar[key]);
    }
    function turn(name, on) {
        const key = find(name).key;
        if (key === "weather") bar.weather.enable = on;
        else bar[key] = on;
    }
    function store(z) { bar.layout = [...z[0], "|", ...z[1], "|", ...z[2]] }

    /// Before that part, or to the end of the zone.
    function move(name, zone, before) {
        if (before === name) return;
        const z = zones.map(l => l.filter(n => n !== name));
        const at = before ? z[zone].indexOf(before) : -1;
        z[zone].splice(at < 0 ? z[zone].length : at, 0, name);
        store(z);
    }
    function add(name) {
        if (find(name).key) return turn(name, true);
        const all = [].concat(...zones);
        let id = name;
        for (let i = 2; all.includes(id); i++) id = name + i;
        move(id, 0, "");
    }
    function away(name) {
        if (find(name).key) turn(name, false);
        else store(zones.map(l => l.filter(n => n !== name)));
    }
    function land() {
        const [name, to] = [dragged, drop];
        dragged = ""; drop = null;
        // Later: this may take away the part whose button is just released.
        if (name && to) Qt.callLater(() => move(name, to.zone, to.before));
    }

    /// Where something let go at `at` ends up. `shown` has the visible parts as
    /// { name, zone, start, end }; the middle goes from `from` to `to`.
    function place(shown, at, from, to) {
        const zone = at < from ? 0 : at > to ? 2 : 1;
        const here = shown.filter(p => p.zone === zone).sort((a, b) => a.start - b.start);
        const next = here.find(p => (p.start + p.end) / 2 > at);
        const line = next ? next.start - 4 : here.length ? here[here.length - 1].end + 4 : at;
        return { zone: zone, before: next?.name ?? "", at: line };
    }

    // What it was when editing began.
    readonly property var kept: ["swapSides", "bottom", "vertical", "cornerStyle", "thickness", "borderless", "showBackground"]
    property var earlier: null
    onEditingChanged: {
        dragged = ""; drop = null;
        if (!editing) return;
        earlier = { layout: Array.from(bar.layout), on: parts.filter(p => p.key).map(p => [p.name, isOn(p.name)]), hide: bar.autoHide.enable, rest: kept.map(k => [k, bar[k]]) };
    }
    function revert() {
        if (!earlier) return;
        bar.layout = earlier.layout;
        for (const [name, on] of earlier.on) turn(name, on);
        for (const [k, v] of earlier.rest) bar[k] = v;
        bar.autoHide.enable = earlier.hide;
    }
    function reset() { bar.layout = usual; bar.swapSides = false }
}
