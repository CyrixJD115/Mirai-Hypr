pragma Singleton
import QtQuick
import Quickshell
import qs.core
import qs.menu
import qs.modules.common

// What is in the bar and in which order. One list with a "|" between the start,
// the middle and the end, so that a change is one change, also for Den. The two
// sidebar buttons are not in it: they stay, and only swap ends.
Singleton {
    id: root
    // `zone`: where it goes when the list does not have it. `key`: its switch.
    // `options`: a switch, a choice (`of`) or a number (`from`, `to`, `step`).
    readonly property var parts: [
        { name: "codex", title: "Codex", icon: "data_usage", zone: 0, key: "bar.showCodex", options: meter("codex") },
        { name: "claude", title: "Claude", icon: "data_usage", zone: 0, key: "bar.showClaude", options: meter("claude") },
        { name: "zcode", title: "ZCode", icon: "data_usage", zone: 0, key: "bar.showZCode", options: meter("zcode") },
        { name: "title", title: "Window", icon: "web_asset", zone: 0, key: "bar.showTitle", flat: true },
        { name: "buttons", title: "Buttons", icon: "apps", zone: 0, key: "bar.showButtons", flat: true, options: [
            { path: "bar.utilButtons.showScreenSnip", text: "Screenshot" }, { path: "bar.utilButtons.showColorPicker", text: "Colour picker" },
            { path: "bar.utilButtons.showScreenRecord", text: "Recording" }, { path: "bar.utilButtons.showMicToggle", text: "Microphone" },
            { path: "bar.utilButtons.showDarkModeToggle", text: "Dark and light" }, { path: "bar.utilButtons.showPerformanceProfileToggle", text: "Power mode" },
            { path: "bar.utilButtons.showKeyboardToggle", text: "Keyboard" }] },
        { name: "resources", title: "Load", icon: "memory", zone: 1, key: "bar.showResources", options: [
            { path: "bar.resources.alwaysShowCpu", text: "Always the processor" }, { path: "bar.resources.alwaysShowSwap", text: "Always swap" }] },
        { name: "media", title: "Song", icon: "music_note", zone: 1, key: "bar.showMedia" },
        { name: "workspaces", title: "Workspaces", icon: "grid_view", zone: 1, key: "bar.showWorkspaces", options: [
            { path: "bar.workspaces.shown", text: "How many", from: 1, to: 20, step: 1 }, { path: "bar.workspaces.showAppIcons", text: "App icons" },
            { path: "bar.workspaces.monochromeIcons", text: "In one colour" }, { path: "bar.workspaces.alwaysShowNumbers", text: "Numbers" }] },
        { name: "clock", title: "Clock", icon: "schedule", zone: 1, key: "bar.showClock", options: [
            { path: "time.format", text: "Hours", of: [["hh:mm", "24"], ["h:mm ap", "12"]] }, { path: "time.secondPrecision", text: "Seconds" }, { path: "bar.verbose", text: "Date" }] },
        { name: "battery", title: "Battery", icon: "battery_full", zone: 1, key: "bar.showBattery" },
        { name: "weather", title: "Weather", icon: "partly_cloudy_day", zone: 2, key: "bar.weather.enable", flat: true, options: [{ path: "bar.weather.useUSCS", text: "Fahrenheit" }] },
        { name: "addons", title: "Add-ons", icon: "extension", zone: 2, key: "bar.showAddons", flat: true },
        { name: "tray", title: "Tray", icon: "inbox", zone: 2, key: "bar.showTray", options: [
            { path: "tray.monochromeIcons", text: "In one colour" }, { path: "tray.invertPinnedItems", text: "Out in the open" }] },
        { name: "space", title: "Space", icon: "expand", zone: 0 },
        { name: "line", title: "Line", icon: "horizontal_rule", zone: 0 }
    ]
    function meter(who) {
        return [{ path: `bar.${who}Meter`, text: "Shows", of: [["gauge", "Gauge"], ["segments", "Segments"], ["percent", "Percent"], ["model", "Model"], ["cards", "Readings"]] },
            { path: `bar.${who}Seconds`, text: "Every", from: 2, to: 60, step: 1, unit: " s" }];
    }
    readonly property var usual: ["codex", "claude", "zcode", "title", "space", "buttons", "|", "resources", "media", "workspaces", "clock", "battery", "|", "weather", "addons", "space2", "tray"]
    readonly property var bar: Config.options.bar
    readonly property bool swapped: bar.swapSides
    readonly property var zones: arrange(Array.from(bar.layout), true)

    property bool editing: false
    property string screen: "" // whose bar is edited
    property string picked: "" // the part whose options are open
    property string dragged: ""
    property var drop: null // { zone, before, at }
    property var strips: ({}) // of each screen, to ask it where its parts are
    readonly property var content: strips[Ui.focused] ?? Object.values(strips)[0] ?? null

    /// Any setting by its path, such as "bar.workspaces.shown".
    function read(path) { return path.split(".").reduce((o, k) => o?.[k], Config.options) }
    function write(path, value) {
        const keys = path.split("."), last = keys.pop();
        keys.reduce((o, k) => o[k], Config.options)[last] = value;
    }

    /// "space2" is a second "space".
    function kind(name) { return name.replace(/\d+$/, "") }
    function find(name) { return parts.find(p => p.name === kind(name)) }

    /// `whole`: with every part that has a switch, also when the list lacks it.
    function arrange(flat, whole) {
        const out = [[], [], []], seen = [];
        let zone = 0;
        for (const name of flat) {
            if (name === "|") { zone = Math.min(2, zone + 1); continue }
            const p = find(name);
            if (!p || seen.includes(name) || (p.key && name !== p.name)) continue;
            seen.push(name);
            out[zone].push(name);
        }
        if (whole) for (const p of parts) if (p.key && !seen.includes(p.name)) out[p.zone].push(p.name);
        return out;
    }
    function flat(z) { return [...z[0], "|", ...z[1], "|", ...z[2]] }

    // ---- an order of its own for a screen; there only what is in it is shown ----

    function ownOf(screen) { const list = bar.own?.[screen]; return list ? Array.from(list) : null }
    function zonesOf(screen) { const own = ownOf(screen); return own ? arrange(own, false) : zones }
    function setOwn(screen, on) {
        const all = Object.assign({}, bar.own ?? {});
        if (on) all[screen] = flat(zones.map(l => l.filter(n => isOn(n, ""))));
        else delete all[screen];
        bar.own = all;
    }

    function isOn(name, screen) {
        const own = ownOf(screen);
        if (own) return own.includes(name);
        const key = find(name)?.key;
        return !key || read(key);
    }
    function store(z) {
        if (ownOf(screen)) bar.own = Object.assign({}, bar.own, { [screen]: flat(z) });
        else bar.layout = flat(z);
    }
    /// Those that could be added there.
    function spare(screen) { return parts.filter(p => (!p.key || !isOn(p.name, screen)) && !(bar.vertical && p.flat)) }

    /// Before that part, or to the end of the zone. One that is away comes back.
    function move(name, zone, before) {
        if (before === name) return;
        const z = zonesOf(screen).map(l => l.filter(n => n !== name));
        const at = before ? z[zone].indexOf(before) : -1;
        z[zone].splice(at < 0 ? z[zone].length : at, 0, name);
        store(z);
        const key = find(name).key;
        if (key && !read(key)) write(key, true); // weather is only fetched then
    }
    /// One place on, over the separators.
    function step(name, by) {
        const z = zonesOf(screen), list = flat(z);
        const from = list.indexOf(name);
        let to = from + by;
        while (list[to] && list[to] !== "|" && !isOn(list[to], screen)) to += by;
        if (from < 0 || !list[to]) return;
        list.splice(from, 1);
        list.splice(to, 0, name);
        store(arrange(list, false));
    }
    /// Its name, or that of one more where there can be several.
    function fresh(name) {
        if (find(name).key) return name;
        const all = [].concat(...zonesOf(screen));
        let id = name;
        for (let i = 2; all.includes(id); i++) id = name + i;
        return id;
    }
    function add(name) {
        const p = find(name);
        if (p.key && !ownOf(screen)) write(p.key, true);
        else move(fresh(name), p.key ? p.zone : 0, "");
    }
    function away(name) {
        if (picked === name) picked = "";
        const key = find(name).key;
        if (key && !ownOf(screen)) write(key, false);
        else store(zonesOf(screen).map(l => l.filter(n => n !== name)));
    }
    function grab(name, screen) { root.screen = screen; dragged = name; drop = null }
    function letGo() { dragged = ""; drop = null }
    function land() {
        const [name, to] = [dragged, drop];
        letGo();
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

    /// Who has to go when there is no room for all: the first of these first.
    readonly property var least: ["line", "addons", "buttons", "title", "media", "weather", "resources", "battery", "zcode", "claude", "codex", "clock", "tray", "workspaces", "space"]
    /// The names that go. `rows` are the repeaters: start, before, centre, after
    /// and end. Those beside the middle get as much room as the wider one, so a
    /// part there can cost one at an end its place: all are weighed together.
    /// `it`: { all, ends, gap, pad, between, beside, centre }, all in pixels.
    function tooMany(rows, it) {
        const [start, before, centre, after, end] = rows.map(row => {
            const list = [];
            for (let i = 0; i < row.count; i++) { const p = row.itemAt(i); if (p?.wanted) list.push(p) }
            return list;
        });
        const sum = (list, gap) => list.reduce((s, p) => s + p.size, 0) + gap * Math.max(0, list.length - 1);
        const group = list => list.length ? sum(list, it.gap) + it.pad * 2 : 0;
        const gone = [];
        for (;;) {
            const beside = Math.max(it.beside, group(before), group(after));
            const middle = (it.centre || group(centre)) + (beside > 0 ? (beside + it.between) * 2 : 0);
            const side = (it.all - middle) / 2 - it.ends;
            const full = [start, end].filter(l => l.length > 0 && sum(l, 10) > side);
            if (full.length === 0 && side >= 0) return gone;
            const from = [...full, before, after, centre].filter(l => l.length > 0);
            const list = [].concat(...from).sort((a, b) => least.indexOf(a.kind) - least.indexOf(b.kind));
            if (list.length === 0) return gone;
            const home = from.find(l => l.includes(list[0]));
            home.splice(home.indexOf(list[0]), 1);
            gone.push(list[0].name);
        }
    }

    // ---- where it is and when it is seen ----

    readonly property real share: Math.max(40, Math.min(100, bar.length)) / 100
    readonly property bool whole: share === 1
    /// The room left free before it, and after it.
    function lead(all) { return Math.round(all * (1 - share) * ({ start: 0, end: 1 }[bar.align] ?? 0.5)) }
    function tail(all) { return Math.round(all * (1 - share)) - lead(all) }
    /// The island sits in the middle of the screen, and needs room there.
    function holdsIsland(all) { return whole || (bar.align !== "start" && bar.align !== "end" && all * share >= 1100) }

    readonly property var ways: [["always", "Always"], ["below", "Over windows"], ["dodge", "Avoids windows"], ["hide", "When needed"]]
    readonly property string way: bar.autoHide.enable ? (bar.autoHide.onlyWindows ? "dodge" : "hide") : bar.reserve ? "always" : "below"
    function setWay(way) {
        bar.autoHide.onlyWindows = way === "dodge";
        bar.reserve = way !== "below";
        bar.autoHide.enable = way === "dodge" || way === "hide";
    }
    /// Whether it is out of sight now, unless something calls it.
    function hidesOn(screen, thick) {
        if (!bar.autoHide.enable) return false;
        if (!bar.autoHide.onlyWindows) return true;
        const m = HyprlandData.monitors.find(m => m.name === screen.name);
        const [x, y, w, h] = bar.vertical ? [bar.bottom ? screen.width - thick : 0, lead(screen.height), thick, screen.height * share]
            : [lead(screen.width), bar.bottom ? screen.height - thick : 0, screen.width * share, thick];
        // Tiled ones reach the edge as soon as the bar leaves it, and Hyprland does not tell when.
        return HyprlandData.windowList.some(o => o.mapped !== false && !o.hidden && (o.workspace.id === m?.activeWorkspace?.id || (m?.specialWorkspace?.id && o.workspace.id === m.specialWorkspace.id))
            && (!o.floating || (o.at[0] - screen.x < x + w && o.at[0] - screen.x + o.size[0] > x && o.at[1] - screen.y < y + h && o.at[1] - screen.y + o.size[1] > y)));
    }

    readonly property var places: [["Top", false, false], ["Bottom", false, true], ["Left", true, false], ["Right", true, true]]
    function isAt(p) { return bar.vertical === p[1] && bar.bottom === p[2] }
    function putAt(p) { bar.bottom = p[2]; bar.vertical = p[1] }
    function isOnScreen(name) { return bar.screenList.length === 0 || Array.from(bar.screenList).includes(name) }
    function putOnScreen(name, on) {
        const all = Quickshell.screens.map(s => s.name);
        const list = all.filter(n => n === name ? on : isOnScreen(n));
        if (list.length > 0) bar.screenList = list.length === all.length ? [] : list; // one has to stay
    }

    // ---- the menu ----

    function rows(name) {
        const p = name ? find(name) : null;
        const own = (p?.options ?? []).filter(o => !o.from).map(o => o.of
            ? { label: o.text, glyph: "style", sub: o.of.map(c => ({ label: c[1], checked: read(o.path) === c[0], keep: true, run: () => write(o.path, c[0]) })) }
            : { label: o.text, glyph: "tune", toggle: true, on: read(o.path) === true, keep: true, run: () => write(o.path, !read(o.path)) });
        const spares = spare(screen);
        return [
            ...own,
            ...(p ? [{ label: `Put away ${p.title}`, glyph: "visibility_off", run: () => away(name) }, { line: true }] : []),
            { label: "Add", glyph: "add_box", off: spares.length === 0, sub: spares.map(s => ({ label: s.title, glyph: s.icon, run: () => add(s.name) })) },
            { label: "Place", glyph: "dock_to_bottom", sub: places.map(o => ({ label: o[0], checked: isAt(o), run: () => putAt(o) })) },
            { label: "When it is seen", glyph: "visibility", sub: ways.map(w => ({ label: w[1], checked: way === w[0], keep: true, run: () => setWay(w[0]) })) },
            { line: true },
            editing ? { label: "Done", glyph: "check", run: () => editing = false } : { label: "Edit the bar", glyph: "dashboard_customize", run: () => { picked = name; editing = true } },
            { label: "All settings", glyph: "settings", run: () => Quickshell.execDetached(["den", "open", "bar"]) }
        ];
    }
    function menu(screen, x, y, name) {
        root.screen = screen;
        Menus.open(screen, x, y, name ? find(name).title : "Bar", () => root.rows(name));
    }

    // ---- taking it back ----

    readonly property var watched: ["layout", "own", "swapSides", "bottom", "vertical", "cornerStyle", "thickness", "length", "align", "gap", "opacity", "borderless", "showBackground", "reserve", "screenList", "autoHide.enable", "autoHide.onlyWindows"].map(k => "bar." + k)
        .concat(parts.filter(p => p.key).map(p => p.key), ...parts.map(p => (p.options ?? []).map(o => o.path)))
    readonly property string now: editing ? JSON.stringify(watched.map(p => read(p) ?? null)) : ""
    property var steps: []
    property string settled: ""
    property bool returning: false
    onNowChanged: if (editing && now !== settled) still.restart()
    Timer { // a slider is one step, not a hundred
        id: still
        interval: 350
        onTriggered: root.settle()
    }
    function settle() {
        still.stop();
        if (now === settled || !editing) return;
        if (settled && !returning) steps = [...steps, settled];
        returning = false;
        settled = now;
    }
    function back(to) {
        const [was, is] = [JSON.parse(to), JSON.parse(now)];
        returning = true;
        watched.forEach((path, i) => { if (JSON.stringify(was[i]) !== JSON.stringify(is[i])) write(path, was[i]) });
        settle();
    }
    function undo() {
        settle();
        if (steps.length === 0) return;
        const last = steps[steps.length - 1];
        steps = steps.slice(0, -1);
        back(last);
    }
    function undoAll() {
        settle();
        if (steps.length === 0) return;
        const first = steps[0];
        steps = [];
        back(first);
    }
    function reset() {
        if (ownOf(screen)) setOwn(screen, false);
        bar.layout = usual;
        bar.swapSides = false;
    }
    onEditingChanged: {
        letGo();
        steps = [];
        settled = "";
        returning = false;
        if (!editing) return picked = "";
        if (!screen || !strips[screen]) screen = Ui.focused;
        settled = now;
    }
}
