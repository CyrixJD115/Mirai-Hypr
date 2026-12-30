pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs
import qs.core
import qs.menu
import qs.services
import qs.modules.common

// The panels at the edges of the screens: what there is, how it changes, and
// where it ended up. See docs/PANELS.md. Den writes the file, so that each change
// can be taken back; here it shows at once.
Singleton {
    id: root
    readonly property string file: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/furarchy/panels.json"
    property bool laid: false // the user's layout is there
    readonly property bool ready: laid && catalog.parts.length > 0
    property var catalog: ({ panel: [], part: [], parts: [] })
    // All that is in the file, and of it the arrangement in use.
    property var whole: ({ main: "", panels: [], profiles: [] })
    readonly property var layout: whole.profiles.find(p => p.name === profile) ?? whole
    property var saved: null // as in the file
    property string problem: ""
    function complain(words) { problem = words; quiet.restart() }
    Timer { id: quiet; interval: 6000; onTriggered: root.problem = "" }

    // What there is when Den is not: never a desktop without a way to anything.
    readonly property var least: ({ main: "", profiles: [], panels: [{ id: "bar", name: "Bar", screens: [], within: "", set: { edge: "top" }, rules: [],
        parts: ["left", "title", "space", "workspaces", "space", "clock", "tray", "right"].map((k, i) => ({ id: k + (k === "space" ? i : ""), kind: k, set: {}, rules: [] })) }] })

    // ---- looking things up ----

    readonly property var panelById: { const m = {}; for (const p of layout.panels) m[p.id] = p; return m }
    readonly property var partById: { const m = {}; for (const p of layout.panels) for (const q of p.parts) m[q.id] = q; return m }
    readonly property var homes: { const m = {}; for (const p of layout.panels) for (const q of p.parts) m[q.id] = p.id; return m }
    readonly property var kinds: { const m = {}; for (const k of catalog.parts) m[k.name] = k; return m }
    readonly property var panelDefaults: defaults(catalog.panel)
    readonly property var partDefaults: { const m = {}, all = defaults(catalog.part); for (const k of catalog.parts) m[k.name] = Object.assign({}, all, defaults(k.options)); return m }
    function defaults(options) { const m = {}; for (const o of options) m[o.key] = o.default; return m }
    function panel(id) { return panelById[id] ?? null }
    function part(id) { return partById[id] ?? null }
    function home(id) { return homes[id] ?? "" }
    function kind(name) { return kinds[name] ?? null }
    // One in a drawer opens out of another panel: where it is, is that one's to say.
    readonly property var bound: ({ where: "all", fit: "content", hide: "drawer", align: "center", shift: 0, super: false, adapt: false, unfold: false })
    function panelOpt(p, key) {
        if (p?.within) {
            if (key === "edge") return panelOpt(panel(home(p.within)), key);
            if (key in bound) return bound[key];
            if (key === "design" && ["hug", "orbit"].includes(over[p.id]?.[key] ?? p.set[key] ?? "hug")) return "floating";
        }
        return over[p?.id]?.[key] ?? p?.set[key] ?? panelDefaults[key];
    }
    function partOpt(q, key) { return over[q?.id]?.[key] ?? q?.set[key] ?? partDefaults[q?.kind]?.[key] }
    function optionsOf(q) { return [...(kinds[q?.kind]?.options ?? []), ...catalog.part] }
    function inForce(option, value) { return !option.when || value(option.when[0]) === option.when[1] }

    // ---- what changes by itself ----

    // While the conditions of a rule hold, what it sets counts. Not while editing:
    // then all is as it is set, and can be seen being set.
    readonly property var ruled: { const out = []; for (const p of layout.panels) for (const it of [p, ...p.parts]) if (it.rules.length) out.push(it); return out }
    readonly property var asks: { // what is asked at all: nothing else is looked at
        const out = [], add = w => { if (!out.includes(w.what)) out.push(w.what) };
        for (const it of ruled) for (const r of it.rules) r.when.forEach(add);
        for (const p of whole.profiles) p.when.forEach(add);
        return out;
    }
    readonly property string overText: {
        const all = {};
        if (ready && !editing) for (const it of ruled) for (const r of it.rules) if (r.when.length && Facts.hold(r.when)) all[it.id] = Object.assign(all[it.id] ?? {}, r.set);
        return JSON.stringify(all); // so that only a change is one
    }
    readonly property var over: JSON.parse(overText)
    function hidden(id) { return over[id]?.hidden === true }
    function setRules(id, rules) {
        change(`${panel(id)?.name ?? called(part(id))}: Rules`, l => { const p = find(l, id), at = p ? null : where(l, id), it = p ?? at?.[0].parts[at[1]]; if (!it) return false; it.rules = JSON.parse(JSON.stringify(rules)) });
    }
    property var signals: ({}) // by name: on. A click switches one, and rules listen
    function signal_(name, on) { const all = Object.assign({}, signals); all[name] = on ?? !all[name]; signals = all }
    property string pointedAt: "" // a part, while rules ask for it

    // ---- profiles ----

    // Whole arrangements. Going to another is no change to any, so it is kept
    // apart from them: what is shown, and what the user chose last.
    readonly property string usual: "Everyday"
    property string profile: usual
    property string chosen: usual
    readonly property var profiles: [{ name: usual, symbol: "home", when: [] }, ...whole.profiles]
    readonly property string calling: ready ? whole.profiles.find(p => p.when.length && Facts.hold(p.when))?.name ?? "" : ""
    property bool known: false // which one it was
    onCallingChanged: if (known) turn.restart()
    onKnownChanged: turn.restart()
    property var answered: null // what was done about it; the user may have gone elsewhere since
    Timer { id: turn; interval: 1200; onTriggered: if (!root.editing && root.answered !== root.calling) { root.answered = root.calling; root.go(root.calling || root.chosen) } } // it may be back in a moment
    function use(name) { // one the user asked for
        if (!profiles.some(p => p.name === name)) return complain(`There is no profile "${name}"`);
        chosen = name;
        go(name);
    }
    function go(name) {
        if (!profiles.some(p => p.name === name)) name = usual;
        if (name !== profile) { save(); letGo(); picked = ""; opened = ({}); profile = name; if (editing) edit("", "", editScreen) }
        if (known) memory.setText(profile + "\n" + chosen + "\n");
    }
    function nextProfile(by) { const all = profiles.map(p => p.name); use(all[(all.indexOf(profile) + by + all.length) % all.length]) }
    function addProfile(name) {
        name = name.trim();
        const taken = n => profiles.some(p => p.name.toLowerCase() === n.toLowerCase());
        let it = name || "Another";
        for (let i = 2; taken(it); i++) it = (name || "Another") + " " + i;
        changeAll(`New profile ${it}`, all => { const l = all.profiles.find(p => p.name === profile) ?? all; all.profiles.push(Object.assign({ name: it, symbol: "", when: [] }, JSON.parse(JSON.stringify({ main: l.main, panels: l.panels })))) });
        use(it);
    }
    function setProfile(name, key, value) {
        if (key === "name") {
            value = value.trim();
            if (!value || value === name) return;
            if (profiles.some(p => p.name !== name && p.name.toLowerCase() === value.toLowerCase())) return complain(`There is a profile "${value}" already`);
        }
        const mine = profile === name, mineToo = chosen === name;
        changeAll(`Profile ${name}`, all => { const p = all.profiles.find(p => p.name === name); if (!p) return false; p[key] = JSON.parse(JSON.stringify(value)) });
        if (key === "name") { if (mineToo) chosen = value; if (mine) go(value) }
    }
    function removeProfile(name) {
        if (profile === name) use(usual);
        if (chosen === name) chosen = usual;
        changeAll(`Removing ${name}`, all => { all.profiles = all.profiles.filter(p => p.name !== name) });
    }
    FileView {
        id: memory
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/furarchy/panel-profile"
        printErrors: false; atomicWrites: true; blockLoading: true
        onLoaded: { const [now, own] = text().split("\n"); root.profile = now || root.usual; root.chosen = own || root.usual; root.known = true }
        onLoadFailed: root.known = true
    }

    // ---- screens ----

    // Of several as large, the one in the middle.
    readonly property string mainScreen: {
        const all = Quickshell.screens;
        if (all.some(s => s.name === layout.main)) return layout.main;
        const area = s => s.width * s.height, most = Math.max(...all.map(area));
        const middle = all.reduce((sum, s) => sum + s.x + s.width / 2, 0) / Math.max(1, all.length);
        const off = s => Math.abs(s.x + s.width / 2 - middle);
        return all.filter(s => area(s) === most).sort((a, b) => off(a) - off(b))[0]?.name ?? "";
    }
    function isOn(p, name) {
        if (hidden(p.id)) return false;
        if (p.within) return !!opened[p.within + "@" + name] || (editing && name === editScreen && trail.includes(p.id)) || (!!drag && sprung.includes(p.within + "@" + name));
        switch (panelOpt(p, "where")) {
        case "main": return name === mainScreen;
        case "others": return name !== mainScreen;
        case "chosen": return p.screens.includes(name);
        }
        return true;
    }
    readonly property var shown: {
        const list = [];
        if (ready) for (const p of layout.panels) for (const s of Quickshell.screens) if (isOn(p, s.name)) list.push(p.id + "@" + s.name);
        return list;
    }

    /// The screens it is on, or would be once its drawer is open.
    function screensFor(id) {
        const p = panel(id);
        return !p ? [] : p.within ? screensFor(home(p.within)) : Array.from(Quickshell.screens).map(s => s.name).filter(n => isOn(p, n));
    }

    // ---- drawers ----

    // A drawer is a part, and what is in it a panel that is `within` it.
    readonly property var insides: { const m = {}; for (const p of layout.panels) if (p.within) m[p.within] = p.id; return m }
    function inside(partId) { return panelById[insides[partId]] ?? null }
    property var opened: ({}) // "part@screen"
    function openDrawer(partId, screenName, on) {
        const key = partId + "@" + screenName;
        if (editing || !!opened[key] === on) return;
        if (on && !inside(partId)) change("A drawer", l => { fill(l, partId) });
        const all = Object.assign({}, opened);
        if (on) all[key] = true; else delete all[key];
        opened = all;
    }
    /// Panels that have to be open for the edited one, or the picked drawer, to be seen.
    readonly property var trail: {
        const out = insides[picked] ? [insides[picked]] : [];
        for (let p = panel(editPanel); p?.within && !out.includes(p.id); p = panel(home(p.within))) out.push(p.id);
        return out;
    }
    property var sprung: [] // opened by holding something over them
    function depthOf(id) { let n = 0; for (let p = panel(id); p?.within; p = panel(home(p.within))) n++; return n }
    /// The panels in these parts, and in the parts of those.
    function brood(l, ids) {
        const out = [];
        for (const p of l.panels) if (p.within && ids.includes(p.within)) out.push(p.id, ...brood(l, p.parts.map(q => q.id)));
        return out;
    }
    function fill(l, partId) {
        const up = l.panels.find(p => p.parts.some(q => q.id === partId)), set = { design: "floating" };
        for (const key of ["thick", "icon", "text", "magnify", "tone", "opacity", "cut", "glow"]) if (key in (up?.set ?? {})) set[key] = up.set[key];
        l.panels.push({ id: fresh(l, "drawer"), name: "Drawer", screens: [], within: partId, set: set, rules: [], parts: [] });
    }
    /// A part like this one, with all that is in it.
    function twin(l, q) {
        const it = { id: fresh(l, q.kind), kind: q.kind, set: JSON.parse(JSON.stringify(q.set)), rules: JSON.parse(JSON.stringify(q.rules)) };
        const p = l.panels.find(p => p.within === q.id);
        // It has to be somewhere before others look for a free name.
        return { part: it, more: () => { if (p) twinPanel(l, p, it.id) } };
    }
    function twinPanel(l, old, within) {
        const p = Object.assign(JSON.parse(JSON.stringify(old)), { id: fresh(l, old.id.replace(/-\d+$/, "")), within: within, parts: [] });
        l.panels.push(p);
        for (const q of old.parts) { const t = twin(l, q); p.parts.push(t.part); t.more() }
        return p.id;
    }

    // With those that are still on their way out.
    property var hosts: []
    onShownChanged: hosts = [...shown, ...hosts.filter(k => !shown.includes(k) && Quickshell.screens.some(s => k.endsWith("@" + s.name)))]
    // Collected: callLater does a function once, with what it was told last.
    property var left: []
    function gone(key) { left.push(key); Qt.callLater(sweep) }
    function sweep() { const out = left; left = []; hosts = hosts.filter(k => shown.includes(k) || !out.includes(k)) }

    // ---- changing it ----

    function change(name, how) {
        return changeAll(name, all => how(all.profiles.find(p => p.name === profile) ?? all));
    }
    function changeAll(name, how) {
        const next = JSON.parse(JSON.stringify(whole));
        const answer = how(next);
        if (answer === false || JSON.stringify(next) === JSON.stringify(whole)) return answer;
        whole = next;
        wish = name;
        soon.restart();
        return answer;
    }
    function find(l, id) { return l.panels.find(p => p.id === id) }
    function where(l, id) { for (const p of l.panels) { const i = p.parts.findIndex(q => q.id === id); if (i >= 0) return [p, i] } return null }
    function put(set, key, value, usual) { if (JSON.stringify(value) === JSON.stringify(usual)) delete set[key]; else set[key] = value }
    function fresh(l, name) {
        const taken = {};
        for (const p of l.panels) { taken[p.id] = true; for (const q of p.parts) taken[q.id] = true }
        for (let i = 1; ; i++) { const id = i === 1 ? name : name + "-" + i; if (!taken[id]) return id }
    }
    function called(q) { return kinds[q?.kind]?.title ?? q?.kind ?? "Part" }

    function setPanel(id, key, value) {
        const title = catalog.panel.find(o => o.key === key)?.title ?? "Name";
        change(`${panel(id)?.name}: ${title}`, l => { const p = find(l, id); if (!p) return false; if (key === "name") p.name = value; else put(p.set, key, value, panelDefaults[key]) });
    }
    function setScreens(id, names) { change(`${panel(id)?.name}: Screens`, l => { const p = find(l, id); if (!p) return false; p.screens = Array.from(names); p.set.where = "chosen" }) }
    function setMain(name) { change("Main screen", l => { l.main = name }) }
    function setPart(id, key, value) {
        const q = part(id);
        const title = optionsOf(q).find(o => o.key === key)?.title ?? key;
        change(`${called(q)}: ${title}`, l => { const at = where(l, id); if (!at) return false; put(at[0].parts[at[1]].set, key, value, partDefaults[q.kind]?.[key]) });
    }
    function addPanel(name, set, parts) {
        return change(`Adding ${name}`, l => {
            const p = { id: fresh(l, name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "panel"), name: name, screens: [], within: "", set: Object.assign({}, set), rules: [], parts: [] };
            l.panels.push(p);
            for (const it of parts ?? []) { const [k, own] = typeof it === "string" ? [it, {}] : it; // a list out of a property is no Array
                const q = { id: fresh(l, k), kind: k, set: Object.assign({}, own), rules: [] }; p.parts.push(q); if (k === "drawer") fill(l, q.id) }
            return p.id;
        });
    }
    function copyPanel(id) {
        const it = panel(id);
        if (it?.within) return copyPart(it.within);
        return change(`Another ${it?.name}`, l => { const old = find(l, id); return old ? twinPanel(l, old, "") : false });
    }
    function held(panels) { return [].concat(...panels.map(id => panel(id).parts.map(q => q.id))) }
    /// The last way to a sidebar has to stay.
    function guarded(ids) {
        for (const id of ids) {
            const q = part(id), k = kinds[q?.kind];
            if (k?.guard && !Object.values(partById).some(o => o.kind === q.kind && !ids.includes(o.id))) { complain(`This is the last button of the ${k.title.toLowerCase()}. Put one somewhere else first.`); return true }
        }
        return false;
    }
    function removePanel(id) {
        const p = panel(id);
        if (p?.within) return removePart(p.within);
        if (!p) return false;
        const all = [id, ...brood(layout, p.parts.map(q => q.id))], parts = held(all);
        if (guarded(parts)) return false;
        if (parts.includes(picked)) picked = "";
        change(`Removing ${p.name}`, l => { l.panels = l.panels.filter(o => !all.includes(o.id)) });
        if (editPanel === id) editPanel = layout.panels[0]?.id ?? "";
        return true;
    }
    function addPart(panelId, kind, index, set) {
        return change(`Adding ${kinds[kind]?.title ?? kind}`, l => {
            const p = find(l, panelId);
            if (!p) return false;
            const q = { id: fresh(l, kind), kind: kind, set: Object.assign({}, set), rules: [] };
            p.parts.splice(index >= 0 ? index : p.parts.length, 0, q);
            if (kind === "drawer") fill(l, q.id);
            return q.id;
        });
    }
    function copyPart(id) {
        const q = part(id), p = panel(home(id));
        return q ? change(`Adding ${called(q)}`, l => { const t = twin(l, q); find(l, p.id).parts.splice(p.parts.indexOf(q) + 1, 0, t.part); t.more(); return t.part.id }) : "";
    }
    function removePart(id) {
        if (!part(id)) return false;
        const all = brood(layout, [id]), parts = [id, ...held(all)];
        if (guarded(parts)) return false;
        if (parts.includes(picked)) picked = "";
        if (all.includes(editPanel)) editPanel = home(id);
        change(`Removing ${called(part(id))}`, l => { const [p, i] = where(l, id); p.parts.splice(i, 1); l.panels = l.panels.filter(o => !all.includes(o.id)) });
        return true;
    }
    function movePart(id, panelId, index) {
        change(`Moving ${called(part(id))}`, l => {
            const at = where(l, id), to = find(l, panelId);
            if (!at || !to || brood(l, [id]).includes(panelId)) return false;
            const q = at[0].parts.splice(at[1], 1)[0];
            to.parts.splice(index >= 0 ? index : to.parts.length, 0, q);
        });
    }
    function stepPart(id, by) {
        const p = panel(home(id));
        const i = p?.parts.findIndex(q => q.id === id) ?? -1;
        if (i >= 0 && p.parts[i + by]) movePart(id, p.id, i + by);
    }

    // ---- keeping it ----

    property string wish: "" // the name of the change that is not saved yet
    property var jobs: []
    property int steps: 0
    property int undone: 0
    readonly property bool canUndo: steps > 0 || soon.running
    readonly property bool canRedo: undone > 0 && !soon.running
    property var began: null // when editing did
    Timer { id: soon; interval: 350; onTriggered: root.save() } // a slider is one step, not a hundred
    function save() {
        soon.stop();
        if (!wish) return;
        jobs.push({ words: ["replace"], now: whole, name: wish });
        wish = "";
        next();
    }
    function busy() { return soon.running || den.running || jobs.length > 0 } // Den does not have all of it yet
    function next() {
        if (den.running || jobs.length === 0) return;
        const job = jobs.shift();
        den.job = job;
        den.command = ["den", "panel", ...job.words];
        den.stdinEnabled = !!job.now;
        den.running = true;
        if (job.now) { den.write(JSON.stringify({ was: saved, now: job.now, name: job.name })); den.stdinEnabled = false }
    }
    Process {
        id: den
        property var job: null
        stderr: StdioCollector { id: errors }
        onExited: code => {
            if (code !== 0) {
                root.complain(errors.text.trim().replace(/^den: /, "") || "The panels could not be saved");
                root.jobs = [];
                root.wish = "";
                soon.stop();
            } else if (job.now) { root.saved = job.now; root.steps++; root.undone = 0 }
            else if (job.words[0] === "undo") { root.steps = Math.max(0, root.steps - 1); root.undone++ }
            else if (job.words[0] === "redo") { root.steps++; root.undone = Math.max(0, root.undone - 1) }
            if (root.jobs.length) Qt.callLater(root.next);
            else if (code !== 0 || !job.now) disk.reload();
        }
    }
    function undo() { save(); jobs.push({ words: ["undo"] }); next() }
    function redo() { save(); jobs.push({ words: ["redo"] }); next() }
    function undoAll() { if (began) { const back = began; changeAll("Panels as they were", all => { Object.assign(all, JSON.parse(JSON.stringify(back))) }); picked = "" } }

    function read(text) {
        const l = JSON.parse(text), ids = {};
        if (!Array.isArray(l.panels)) throw Error("no list of panels");
        const plain = o => o && typeof o === "object" && !Array.isArray(o) ? o : {};
        const once = id => { if (typeof id !== "string" || !id || ids[id]) throw Error(`"${id}" is there twice, or has no name`); ids[id] = true; return id };
        const list = v => Array.isArray(v) ? v : [];
        const conds = v => list(v).filter(w => w && typeof w.what === "string").map(w => ({ what: w.what, how: String(w.how), value: w.value }));
        const rules = v => list(v).map(r => ({ when: conds(r?.when), set: plain(r?.set) }));
        const one = l => { const all = { main: String(l.main ?? ""), panels: list(l.panels).map(p => ({ id: once(p.id), name: String(p.name || p.id), screens: Array.isArray(p.screens) ? p.screens : [], within: typeof p.within === "string" ? p.within : "", set: plain(p.set), rules: rules(p.rules),
            parts: (p.parts ?? []).map(q => ({ id: once(q.id), kind: String(q.kind), set: plain(q.set), rules: rules(q.rules) })) })) }; free(all); return all };
        const all = one(l);
        all.profiles = list(l.profiles).map(p => { for (const id of Object.keys(ids)) delete ids[id]; return Object.assign({ name: String(p.name), symbol: String(p.symbol ?? ""), when: conds(p.when) }, one(p)) });
        return all;
    }
    /// As Den does it: one whose drawer is gone, or is in itself, stands alone.
    function free(l) {
        for (const p of l.panels) {
            let at = p, steps = 0;
            while (at.within) {
                const up = l.panels.find(o => o.parts.some(q => q.id === at.within && q.kind === "drawer"));
                if (!up) { at.within = ""; break }
                if (++steps > l.panels.length) { p.within = ""; break }
                at = up;
            }
        }
    }
    FileView {
        id: disk
        path: root.file
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: {
            // Our own change is on its way; the file is behind.
            if (soon.running || den.running || root.jobs.length) return;
            try {
                const now = root.read(text());
                root.saved = now;
                if (JSON.stringify(now) !== JSON.stringify(root.whole)) root.whole = now;
                root.laid = true;
            } catch (e) { root.complain("panels.json · " + e); root.settle() }
        }
        onLoadFailed: if (!first.running) root.settle()
    }
    function settle() { if (!laid) { whole = least; laid = true } }
    FileView {
        path: Quickshell.shellPath("panel/catalog.json")
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.catalog = JSON.parse(text()) } catch (e) { console.warn("panel/catalog.json:", e) } }
    }
    Process { // once: the bar and the dock from before become panels
        id: first
        running: true
        command: ["den", "panel", "adopt"]
        stderr: StdioCollector { onStreamFinished: if (text.trim()) console.warn("den panel adopt:", text.trim()) }
        onExited: disk.reload()
    }

    // ---- editing ----

    property bool editing: false
    property string editPanel: ""
    property string editScreen: ""
    property string picked: ""
    property var drag: null
    property var drop: null
    function edit(panelId, partId, screenName) {
        const shownHere = shown.filter(k => k.endsWith("@" + (screenName || Ui.focused))).map(k => k.split("@")[0]);
        editPanel = panelId || home(partId) || shownHere[0] || layout.panels[0]?.id || "";
        picked = partId || "";
        const on = screensFor(editPanel);
        editScreen = on.includes(screenName) ? screenName : on.includes(Ui.focused) ? Ui.focused : on[0] ?? Ui.focused;
        editing = true;
    }
    onEditingChanged: {
        letGo();
        opened = ({});
        GlobalStates.barOpen = true;
        if (editing) { save(); began = JSON.parse(JSON.stringify(whole)); steps = 0; undone = 0; HyprlandData.updateLayers() }
        else { save(); picked = ""; began = null; turn.restart() }
    }
    onWholeChanged: if (laid && !whole.profiles.some(p => p.name === profile) && profile !== usual) go(usual)
    onLayoutChanged: {
        if (picked && !part(picked)) picked = "";
        if (editPanel && !panel(editPanel)) editPanel = layout.panels[0]?.id ?? "";
    }
    function grab(what) {
        const q = what.id ? part(what.id) : null, k = kinds[q?.kind ?? what.kind];
        if (!k) return;
        HyprlandData.updateLayers();
        drop = null;
        drag = { id: q?.id ?? "", kind: k.name, title: what.title ?? k.title, symbol: what.symbol ?? k.symbol, set: what.set ?? null, x: what.x ?? -1000, y: what.y ?? -1000 };
    }
    function dragTo(x, y) {
        if (!drag) return;
        drag = Object.assign({}, drag, { x: x, y: y });
        // A drawer lies over the room of the panel it comes from, and never in itself.
        const own = drag.id ? brood(layout, [drag.id]) : [];
        const keys = Object.keys(views).filter(k => shown.includes(k) && !own.includes(k.split("@")[0])).sort((a, b) => depthOf(b.split("@")[0]) - depthOf(a.split("@")[0]));
        for (const key of keys) {
            const to = views[key].dropAt(x, y);
            if (to < 0) continue;
            const [id, screenName] = key.split("@"), over = views[key].drawerAt(x, y);
            const wish = over && over !== drag.id ? over + "@" + screenName : "";
            if (wish !== spring.of) { spring.of = wish; if (wish) spring.restart(); else spring.stop() }
            if (drop?.panel !== id || drop.screen !== screenName || drop.index !== to) drop = { panel: id, screen: screenName, index: to };
            return;
        }
        spring.stop(); spring.of = "";
        drop = null;
    }
    Timer { id: spring; property string of: ""; interval: 380; onTriggered: if (root.drag && of && !root.sprung.includes(of)) root.sprung = [...root.sprung, of] }
    function letGo() { spring.stop(); spring.of = ""; drag = null; drop = null; sprung = [] }
    function land() {
        const [what, to] = [drag, drop];
        letGo();
        if (!what || !to) return "";
        if (panel(to.panel)?.within) { editPanel = to.panel; editScreen = to.screen } // it stays open
        // Later: this may take away the thing whose button is just released.
        if (what.id) Qt.callLater(root.movePart, what.id, to.panel, to.index);
        else Qt.callLater(() => { picked = addPart(to.panel, what.kind, to.index, what.set) || "" });
        return to.panel;
    }

    // ---- files and apps that are dropped ----

    /// An app gets a button with its windows, a file or an address one that opens it.
    function carry(id) { away.stop(); const open = sprung; grab(id ? { kind: "apps", set: { own: id, only: "pinned" } } : { kind: "run" }); sprung = open }
    // Between a drawer and its panel there is a gap: what is open stays for a moment.
    function leaveDrag(key) { away.of = key; away.restart() }
    Timer { id: away; property string of: ""; interval: 500; onTriggered: if (!root.editing) root.letGo() }
    function putDown(urls) {
        away.stop();
        const what = drag, to = drop;
        letGo();
        if (!what || !to) return;
        if (what.set) return void addPart(to.panel, what.kind, to.index, what.set);
        urls = Array.from(urls).map(String).slice(0, 8);
        const paths = urls.map(u => u.startsWith("file://") ? decodeURIComponent(u.slice(7)) : "");
        kindOf.begin({ urls: urls, paths: paths, to: to });
    }
    Process {
        id: kindOf
        property var job: null
        function begin(what) { if (running) return; job = what; command = ["sh", "-c", 'for f; do if [ -d "$f" ]; then echo folder_open; elif [ -e "$f" ]; then case $(file -Lb --mime-type -- "$f") in image/*) echo image;; video/*) echo movie;; audio/*) echo music_note;; text/*) echo description;; application/pdf) echo picture_as_pdf;; *zip*|*compressed*|*tar*) echo folder_zip;; *) echo draft;; esac; else echo; fi; done', "sh", ...what.paths]; running = true }
        stdout: StdioCollector { id: kindSaid }
        onExited: {
            const { urls, paths, to } = job, signs = kindSaid.text.split("\n"), quote = s => "'" + s.replace(/'/g, "'\\''") + "'";
            const all = urls.map((u, i) => paths[i] ? (signs[i] ? { symbol: signs[i], words: paths[i].replace(/\/+$/, "").split("/").pop() || "/", tip: paths[i], click: "xdg-open " + quote(paths[i]) } : null)
                : /^https?:/.test(u) ? { symbol: "link", words: u.replace(/^https?:\/\/(www\.)?/, "").split(/[/?#]/)[0], tip: u, click: "xdg-open " + quote(u) } : null).filter(Boolean);
            if (!all.length) return;
            root.change(all.length > 1 ? `Adding ${all.length} files` : `Adding ${all[0].words}`, l => {
                const p = root.find(l, to.panel);
                if (!p) return false;
                all.forEach((set, i) => p.parts.splice(to.index + i, 0, { id: root.fresh(l, "run"), kind: "run", set: set, rules: [] }));
            });
        }
    }

    // ---- by keyboard or controller ----

    property string walking: "" // the screen it is on
    property string walkedTo: "" // the part under the light
    function walk(screenName) { if (editing) return; walking = walking ? "" : screenName || Ui.focused }

    // ---- where they are ----

    property var views: ({})
    function enlist(host) { views = Object.assign({}, views, { [host.key]: host }); layers.restart() }
    function dismiss(host) { if (views[host.key] === host) { const all = Object.assign({}, views); delete all[host.key]; views = all } }
    function measure() { layers.restart() } // Hyprland has moved them, but does not tell
    Timer { id: layers; interval: 400; onTriggered: HyprlandData.updateLayers() }
    function hostOf(item) {
        for (let i = item; i; i = i.parent) if (i.panelHost) return i.panelHost;
        return null;
    }
    function reach(screenName, edge) {
        let sum = 0;
        for (const v of Object.values(views)) if (v.screenName === screenName && v.edge === edge && v.mode === "always" && v.visible) sum += v.depth;
        return sum;
    }
    function islandSpot(screenName) {
        for (const v of Object.values(views)) if (v.screenName === screenName && v.islandAt && !v.vertical) return v.islandAt;
        return null;
    }
    readonly property bool swapped: Config.options.bar.swapSides

    // ---- what a click or a scroll does ----

    function act(name, command, screenName) {
        switch (name) {
        case "launcher": Ui.toggleLauncher(screenName); break;
        case "overview": GlobalStates.overviewOpen = !GlobalStates.overviewOpen; break;
        case "left": GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen; break;
        case "right": GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen; break;
        case "media": GlobalStates.mediaControlsOpen = !GlobalStates.mediaControlsOpen; break;
        case "edit": if (editing) editing = false; else edit("", "", screenName); break;
        case "den": Quickshell.execDetached(["den"]); break;
        case "desktop": Hyprland.dispatch("hl.dsp.focus({ workspace = 'emptym' })"); break;
        case "signal": if (command) signal_(command); break;
        case "command": if (command) Quickshell.execDetached(["sh", "-c", command]); break;
        }
    }
    function scroll(name, up) {
        switch (name) {
        case "volume": if (up) Audio.incrementVolume(); else Audio.decrementVolume(); break;
        case "brightness": if (up) Brightness.increaseBrightness(); else Brightness.decreaseBrightness(); break;
        case "workspaces": Hyprland.dispatch(`hl.dsp.focus({ workspace = '${up ? "r-1" : "r+1"}' })`); break;
        }
    }

    // ---- the menu ----

    /// Switches and choices of these options as rows of a menu.
    function rows(options, value, set) {
        return options.filter(o => ["switch", "choice"].includes(o.kind) && inForce(o, value)).map(o => o.kind === "switch"
            ? { label: o.title, glyph: "tune", toggle: true, on: value(o.key) === true, keep: true, run: () => set(o.key, !value(o.key)) }
            : { label: o.title, glyph: "style", sub: () => o.of.map(c => ({ label: c[1], checked: value(o.key) === c[0], keep: true, run: () => set(o.key, c[0]) })) });
    }
    function menuRows(screenName, panelId, partId) {
        const p = panel(panelId), q = part(partId), k = kinds[q?.kind];
        if (!p) return [];
        const mine = q ? rows(k?.options ?? [], key => partOpt(part(partId), key), (key, v) => setPart(partId, key, v)).slice(0, 7) : [];
        const index = q ? p.parts.findIndex(o => o.id === partId) + 1 : -1;
        const add = (catalog.parts).map(s => ({ label: s.title, glyph: s.symbol, run: () => addPart(panelId, s.name, index, {}) }));
        const pick = key => rows(catalog.panel.filter(o => o.key === key), name => panelOpt(panel(panelId), name), (name, v) => setPanel(panelId, name, v));
        return [
            ...mine,
            ...(q ? [{ label: `Set up ${k?.title ?? q.kind}…`, glyph: "tune", run: () => edit(panelId, partId, screenName) }, { label: "Another one", glyph: "content_copy", run: () => copyPart(partId) },
                { label: "Put it away", glyph: "visibility_off", danger: true, run: () => removePart(partId) }, { line: true }] : []),
            { label: "Add a part", glyph: "add_box", sub: add },
            ...(p.within ? [] : [...pick("edge"), ...pick("hide")]), ...pick("design"),
            { line: true },
            editing ? { label: "Done", glyph: "check", run: () => editing = false } : { label: "Edit panels", glyph: "dashboard_customize", run: () => edit(panelId, "", screenName) },
            ...(whole.profiles.length ? [{ label: "Profile", glyph: "switch_account", sub: () => profiles.map(p => ({ label: p.name, checked: p.name === profile, keep: true, run: () => use(p.name) })) }] : []),
            { label: "All settings", glyph: "settings", run: () => Quickshell.execDetached(["den", "open", "bar"]) }
        ];
    }
    function menu(screenName, x, y, panelId, partId) {
        Menus.open(screenName, x, y, partId ? called(part(partId)) : panel(panelId)?.name ?? "Panel", () => root.menuRows(screenName, panelId, partId));
    }

    IpcHandler {
        target: "panels"
        function edit(): void { if (root.editing) root.editing = false; else root.edit("", "", Ui.focused) }
        function pick(id: string): void { if (root.part(id)) root.edit("", id, ""); else root.edit(id, "", "") }
        function done(): void { root.editing = false }
        function undo(): void { root.undo() }
        function redo(): void { root.redo() }
        function reload(): void { disk.reload() }
        /// Go through the panels with the keys or a controller.
        function walk(): void { root.walk("") }
        function walked(): string { return root.walking && root.walkedTo }
        /// To another arrangement; also "next" and "previous".
        function profile(name: string): void { if (name === "next") root.nextProfile(1); else if (name === "previous") root.nextProfile(-1); else root.use(name) }
        function profiles(): string { return JSON.stringify({ now: root.profile, chosen: root.chosen, all: root.profiles.map(p => p.name) }) }
        /// For rules: "on", "off", or anything else to switch it.
        function tell(name: string, how: string): void { root.signal_(name, how === "on" ? true : how === "off" ? false : undefined) }
        function rules(): string { return root.overText }
        function signals(): string { return JSON.stringify(Object.keys(root.signals).filter(k => root.signals[k])) }
        /// Opens a drawer, or closes it. For shortcuts.
        function drawer(id: string): void { const on = root.screensFor(root.home(id)), s = on.includes(Ui.focused) ? Ui.focused : on[0] ?? ""; if (root.kinds[root.part(id)?.kind] && root.part(id).kind === "drawer" && s) root.openDrawer(id, s, !root.opened[id + "@" + s]) }
        function menu(id: string): void { root.menu(Ui.focused, 400, 60, root.part(id) ? root.home(id) : id, root.part(id) ? id : "") }
        /// Where everything is, for tests and agents: in pixels of the desktop.
        function places(): string {
            const out = {};
            for (const key of Object.keys(root.views)) out[key] = root.views[key].places();
            return JSON.stringify(out);
        }
    }
}
