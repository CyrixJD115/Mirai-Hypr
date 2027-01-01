import QtQuick
import Rt

Window {
    id: root
    width: 1200; height: 820
    minimumWidth: 720; minimumHeight: 480
    visible: true
    title: Rt.state.title
    color: Look.ink
    readonly property var here: Rt.state.page ?? ({ name: "", large: "", kind: "", sections: [] })

    Item { id: card; Binding { target: Look; property: "effects"; value: card.GraphicsInfo.api !== GraphicsInfo.Software } }

    // ---- what a page may ask for ----

    /// A command; what it refuses is said.
    function ask(name, args) { return Rt.call(name, args).catch(e => { say(e.message, true); return null }) }
    /// The same, and the words it answers are said, also when the page that asked was left meanwhile.
    function tell(name, args) { return ask(name, args).then(words => { if (words && typeof words === "string") say(words); return words }) }
    // While something is dragged only the latest value counts.
    property var underway: ({})
    function latest(key, send) {
        if (key in underway) { underway[key] = send; return }
        underway[key] = null;
        const next = () => { const more = underway[key]; delete underway[key]; if (more) latest(key, more) };
        send().then(next, next);
    }
    function set(key, value) { latest(key, () => ask("set", [key, value])) }
    function step(back) { ask("step", back).then(words => { if (words) say(words) }) }
    /// Something done to the panels. What was only moved a little needs no words.
    function panel(op, quiet) { return ask("panel", op).then(name => { if (name && !quiet && op.do !== "set") say(name + ".", false, op.do === "remove") }) }
    function remove(id) { panel({ do: "remove", id: id }) }
    property var after: null
    /// The page that is wanted. The list and the emblem are there at once; what
    /// is on the old page leaves first, quickly and the other way round.
    property string target: ""
    onHereChanged: if (!leaving.running && !sent) target = here.name
    property bool sent: false
    /// Set by a page with something that is not saved yet. It gets what is to happen, asks, and
    /// does it or not; `stay` says that this page goes on being the one.
    property var holding: null
    onClosing: close => { if (holding) { close.accepted = false; holding(() => root.close()) } }
    /// Something else on the same page: what is there leaves, `act` is done (it promises when), and what is new arrives.
    property var turned: null
    function turn(act) {
        if (sent || leaving.running) return;
        turned = act;
        leave();
    }
    /// Theme Studio, with the draft that this command makes. Nothing leaves before there is one.
    function studio(name, args) {
        if (holding) { holding(() => studio(name, args), true); return }
        ask(name, args).then(made => { if (!made) return; if (here.name === "Themes") turn(() => ask("studio.show")); else go("Themes") });
    }
    function go(name, then) {
        if (holding && name !== target) { holding(() => go(name, then)); return }
        if (name === target) {
            if (leaving.running || sent) after = then ?? after; else if (then) then();
            return;
        }
        after = then ?? null;
        wave?.hurry();
        behind.loose = true;
        target = name;
        if (sent) return; // goes on to this one from there
        if (name === here.name) { leaving.stop(); come(); return }
        if (leaving.running) return;
        leave();
    }
    function leave() {
        if (Look.opening && !coming.running) clock = span;
        coming.stop();
        if (Look.opening && clock > 0) leaving.restart(); else send();
    }
    function send() {
        const name = target, act = turned;
        sent = true; turned = null;
        (act ? act() : ask("go", name)).then(() => {
            sent = false;
            if (target !== name && target !== here.name) { send(); return }
            target = here.name;
            arrive();
        });
    }
    function wear(name) { if (holding) { holding(() => wear(name), true); return } ask("wear", name).then(title => { if (title) say("Wearing " + title + ".", false, true) }) }
    /// To what was found: its page, the row, and a light on it.
    function lead(hit) {
        go(hit.go, () => {
            if (hit.needs) { say(`“${hit.name}” only counts with ${hit.needs} on.`); return }
            if (hit.pick) { ask("pick", hit.pick).then(() => Qt.callLater(show, hit.row)); return }
            if (hit.row && here.kind === "everything") Rt.call("filter", hit.row.replace(/^hypr:/, "")).then(() => Qt.callLater(show, hit.row));
            else if (hit.row) Qt.callLater(show, hit.row);
        });
    }
    function show(key) {
        if (!key || !body.item?.find(key)) return;
        wait.key = key; wait.restart();
    }
    // Once what was folded away has its height. In a list it may be another item by then.
    Timer { id: wait; property string key; interval: Look.slow + 30; onTriggered: { const line = body.item?.find(key); if (line) { page.reveal(line); line.line.light() } } }

    // ---- the page and its arrival: one clock for all of it ----

    property real clock: 1e6
    readonly property real span: Look.opening * 1.8
    readonly property real frames: (Look.o.every ?? true) || !Look.o.fps ? 0 : 1000 / Look.o.fps
    readonly property real beat: frames > 0 && clock < 1e6 ? Math.floor(clock / frames) * frames : clock
    function part(i) { return Look.opening ? Math.max(0, Math.min(1, (beat - Math.min(14, i) * Math.min(32, Look.opening * 0.055)) / Look.opening)) : 1 }
    NumberAnimation { id: coming; target: root; property: "clock"; to: root.span; onFinished: { root.clock = 1e6; behind.loose = false } }
    NumberAnimation { id: leaving; target: root; property: "clock"; to: 0; duration: Look.opening * 0.35; easing.type: Easing.InQuad; onFinished: root.send() }
    function come() {
        if (!Look.opening) { clock = 1e6; behind.loose = false; return }
        coming.duration = Math.max(1, span - clock); // as fast from halfway
        coming.restart();
    }
    function arrive() {
        page.contentY = 0;
        clock = 0;
        come();
        if (after) { const then = after; after = null; Qt.callLater(then) }
    }
    Connections {
        target: Rt
        function onSaid(name, data) {
            if (name === "went") root.arrive();
            else if (name === "to") root.go(data);
            else if (name === "say") root.say(data, true);
        }
    }
    // The window stands first. Its page glides in anyway, and is read and made after the first picture.
    property bool drawn: false
    onDrawnChanged: { body.load(); arrive() }
    Connections { target: root; enabled: !root.drawn; function onFrameSwapped() { root.drawn = true } }
    Timer { running: !root.drawn; interval: 250; onTriggered: root.drawn = true } // should nobody see it yet
    Component.onCompleted: { behind.enter(); if (Look.opening) clock = 0 }

    // ---- over the page ----

    property string over: ""        // find, past, ask
    property string last: ""
    property Item before: null
    onOverChanged: {
        if (over) { if (!last) before = activeFocusItem; last = over }
        else { (before ?? body).forceActiveFocus(); last = "" }
        if (over !== "ask") answer(false);
    }
    /// Asks before something that cannot be undone: { title, text, yes, no, danger }. Promises an answer.
    property var question: null
    property var asker: null
    function confirm(q) { answer(false); return new Promise(done => { question = q; asker = done; over = "ask" }) }
    function answer(yes) {
        const done = asker;
        asker = null;
        if (over === "ask") over = "";
        if (done) done(yes);
    }
    /// Files, chosen in the desktop's own dialog: { title, folder, filters, many, save, dir }.
    /// Promises their paths, none when nothing was chosen. A test puts its own answer here.
    property var choose: q => Rt.call("choose", q).catch(e => { say(e.message, true); return [] })
    // Tab goes round within it.
    onActiveFocusItemChanged: {
        if (!over || !activeFocusItem || !inside.item) return;
        const mine = it => { for (let p = it; p; p = p.parent) if (p === modal) return true; return false };
        const from = activeFocusItem;
        if (mine(from)) return;
        const first = inside.item.nextItemInFocusChain(true);
        if (!mine(first)) return;
        let to = first;
        if (from.focusReason === Qt.BacktabFocusReason) for (let it = first; it && mine(it); it = it.nextItemInFocusChain(true)) { to = it; if (it.nextItemInFocusChain(true) === first) break }
        to.forceActiveFocus(Qt.TabFocusReason);
    }

    // ---- another theme goes over all of it as one wave ----

    readonly property var wanted: Rt.state.look
    property Wave wave: null
    onWantedChanged: {
        // Under a hand that moves, the hand is the animation.
        if (wanted.dragged && (!wave || wave.begun)) { Look.o = wanted; return }
        const same = (...keys) => keys.every(k => JSON.stringify(Look.o[k]) === JSON.stringify(wanted[k]));
        const theme = !same("colors", "logo", "bits"), letters = !same("fonts", "caps");
        if (wave && !wave.begun) return; // puts on what there is by then
        if (!theme && !letters || !wanted.motion || !Look.motion || !Look.effects || !root.visible) { Look.o = wanted; return }
        const before = wave;
        // What is halfway belongs to the picture of what was there.
        if (before) before.parent = stage;
        const at = Date.now() - Look.sparked < 1500 ? Look.spark : mouse.hovered ? mouse.point.position : Qt.point(behind.cx, behind.cy + behind.shift);
        const next = wave = waves.createObject(root.contentItem, { from: stage, origin: at, soft: !theme });
        next.taken.connect(() => { before?.destroy(); Look.o = root.wanted });
    }
    Component { id: waves; Wave { z: 9 } }

    // ---- where the emblem is ----

    readonly property bool atHome: target === "Home"
    /// No room beside Home: the emblem stands beside the name, and scrolls with it.
    readonly property bool tight: width - 208 < 890
    readonly property vector4d orbit: {
        if (!atHome) return Qt.vector4d(158, 50, 17, 0.9);
        if (tight) return Qt.vector4d(208 + Math.min(46 + 572, width - 208 - 46) - 62, 100, 40, 1);
        const room = width - 208, core = Math.max(70, Math.min(210, height * 0.19, room * 0.145));
        return Qt.vector4d(width - Math.max(core * 1.05, Math.min(core * 2.4, (room - 640) * 0.5)), height * 0.5, core, 1);
    }
    /// The load of the processor, on the ring around it.
    property real charge: 0
    readonly property alias pulse: pulse
    Pulse { id: pulse; wanted: root.active && (root.atHome || root.here.kind === "home") }

    Item {
        id: stage
        anchors.fill: parent

        Backdrop {
            id: behind
            anchors.fill: parent
            pulse: pulse; pointer: mouse.point.position; near: mouse.hovered; side: nav.width; goal: root.orbit; charge: root.charge
            shift: root.atHome && root.tight ? -page.contentY : 0
            energy: root.wave?.begun && !root.wave.soft ? (1 - root.wave.t) * 0.9 : 0
        }
        HoverHandler { id: mouse }
        Nav { id: nav; height: parent.height; win: root }
        Rectangle { x: nav.width; width: 1; height: parent.height; color: Look.fade(Look.line, 0.35) }

        Flickable {
            id: page
            objectName: "page"
            anchors { left: nav.right; leftMargin: 1; right: parent.right; top: parent.top; bottom: parent.bottom }
            contentWidth: width; contentHeight: column.height + 108
            boundsBehavior: Flickable.StopAtBounds
            acceptedButtons: Qt.NoButton // the wheel and fingers scroll; the mouse works the controls
            clip: true
            onContentYChanged: root.wave?.hurry()
            function reveal(item) {
                const y = item.mapToItem(contentItem, 0, 0).y;
                slip.to = Math.max(0, Math.min(contentHeight - height, y - height * 0.35));
                if (Look.motion) slip.restart(); else contentY = slip.to;
            }
            NumberAnimation { id: slip; target: page; property: "contentY"; duration: Look.slow; easing.type: Easing.OutCubic }
            // What is reached with Tab must be in sight.
            Connections {
                target: root
                function onActiveFocusItemChanged() {
                    const it = root.activeFocusItem;
                    if (!it || it.focusReason !== Qt.TabFocusReason && it.focusReason !== Qt.BacktabFocusReason) return;
                    for (let p = it; p; p = p.parent) if (p === page.contentItem) {
                        const y = it.mapToItem(page.contentItem, 0, 0).y;
                        if (y < page.contentY + 20 || y + it.height > page.contentY + page.height - 20) page.reveal(it);
                        return;
                    }
                }
            }
            Column {
                id: column
                x: 46; y: 38
                width: Math.min(980, page.width - 92)
                spacing: 22
                Frame {
                    visible: root.here.kind !== "home"
                    bare: true
                    a: root.part(0)
                    width: parent.width; height: head.height
                    Column {
                        id: head
                        width: parent.width; spacing: 10
                        Words { caps: true; text: body.item?.name || root.here.name; color: Look.second }
                        Words { title: true; width: parent.width; text: body.item?.large || root.here.large; wrapMode: Text.WordWrap; size: 32; font.weight: Font.Light }
                    }
                    DragHandler { target: null; onActiveChanged: if (active) root.startSystemMove() }
                }
                Loader {
                    id: body
                    width: parent.width
                    // By its file, so that a page is read when it is opened and not with the window.
                    readonly property string what: root.here.file ? "pages/" + root.here.file : ({ panels: "PanelsPage", about: "About", home: "Home" })[root.here.kind] ?? (root.here.kind ? "Rows" : "")
                    function load() { if (root.drawn) setSource(what ? what + ".qml" : "", { win: root }) }
                    onWhatChanged: load()
                }
            }
        }
        Rectangle { // how far down
            readonly property real part: page.height / Math.max(1, page.contentHeight)
            anchors { right: parent.right; rightMargin: 3 }
            visible: part < 1
            width: 6; height: Math.max(40, page.height * part); radius: 3
            y: (page.height - height) * page.contentY / Math.max(1, page.contentHeight - page.height)
            color: Look.fade(Look.line, rail.containsMouse || rail.pressed || page.moving ? 0.9 : 0.35)
            Behavior on color { ColorAnimation { duration: Look.quick } }
            MouseArea { id: rail; anchors { fill: parent; margins: -4 } hoverEnabled: true; preventStealing: true; property real from; onPressed: m => from = m.y; onPositionChanged: m => { if (pressed) page.contentY = Math.max(0, Math.min(page.contentHeight - page.height, page.contentY + (m.y - from) * page.contentHeight / page.height)) } }
        }
        Press { anchors { right: parent.right; top: parent.top; margins: 12 } glyph: "\u{F0156}"; Accessible.name: "Close"; onClicked: root.close() }

        Item {
            id: modal
            anchors.fill: parent
            // Stays while it closes.
            property string what: ""
            Connections { target: root; function onOverChanged() { if (root.over) modal.what = root.over } }
            property real a: root.over ? 1 : 0
            Behavior on a { NumberAnimation { duration: root.over ? Look.opening * 0.7 : Look.opening * 0.35 } }
            visible: a > 0
            Rectangle { anchors.fill: parent; color: Look.fade(Look.ink, 0.72 * modal.a) }
            MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: root.over = ""; onWheel: {} }
            Frame {
                a: modal.a; solid: 0.94
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.max(40, (parent.height - height) * 0.42)
                width: Math.min(modal.what === "past" ? 620 : modal.what === "ask" ? 440 : 520, parent.width - 40); height: inside.height + 48
                MouseArea { anchors.fill: parent }
                Loader {
                    id: inside
                    x: 24; y: 24; width: parent.width - 48
                    active: modal.visible
                    readonly property string what: ({ past: "Past", ask: "Ask" })[modal.what] ?? "Finder"
                    onWhatChanged: load()
                    Component.onCompleted: load()
                    function load() { setSource(what + ".qml", { win: root }) }
                }
            }
        }
        Frame { // what happened
            id: toast
            property string words: ""
            property bool bad: false
            property bool undo: false
            property bool shown: false
            a: shown ? 1 : 0
            Behavior on a { NumberAnimation { duration: Look.opening * (toast.shown ? 0.7 : 0.35) } }
            onAChanged: if (a === 0 && next) { const n = next; next = null; root.say(...n) }
            property var next: null
            visible: a > 0
            small: true; solid: 0.97; tone: bad ? Look.danger : Look.accent
            anchors { right: parent.right; bottom: parent.bottom; margins: 26 }
            width: line.width + (undo ? 30 : 44); height: Math.max(44, line.height + 20)
            Row {
                id: line
                x: 22; anchors.verticalCenter: parent.verticalCenter; spacing: 18
                Words { id: text; objectName: "toast"; width: Math.min(implicitWidth, 440); wrapMode: Text.WordWrap; anchors.verticalCenter: parent.verticalCenter; text: toast.words; color: toast.bad ? Look.danger : Look.fg }
                Press { visible: toast.undo; words: "Undo"; tone: "main"; onClicked: { toast.shown = false; root.step(true) } }
            }
            TapHandler { onTapped: toast.shown = false }
            Timer { id: rest; interval: 5000; onTriggered: toast.shown = false }
        }
    }

    readonly property alias telling: toast.shown
    function say(words, bad, undo) {
        // One goes before another comes, instead of changing under the reader's eyes.
        if (toast.a > 0 && toast.words !== words && Look.opening) { toast.next = [words, bad, undo]; toast.shown = false; return }
        toast.next = null;
        toast.words = words; toast.bad = !!bad; toast.undo = !!undo; toast.shown = true; rest.restart();
    }

    Shortcut { sequences: ["Ctrl+K", "Ctrl+F"]; onActivated: root.over = root.over === "find" ? "" : "find" }
    Shortcut { sequence: "Ctrl+H"; onActivated: root.over = root.over === "past" ? "" : "past" }
    Shortcut { sequence: "Ctrl+Z"; onActivated: root.step(true) }
    Shortcut { sequences: ["Ctrl+Shift+Z", "Ctrl+Y"]; onActivated: root.step(false) }
    Shortcut { sequence: "Ctrl+1"; onActivated: root.go("Home") }
    Shortcut { sequence: "Ctrl+2"; onActivated: root.go("Themes") }
    Shortcut { sequence: "Ctrl+N"; onActivated: root.studio("studio.fresh") }
    Shortcut { sequence: "Escape"; enabled: root.over !== "" || toast.shown; onActivated: { if (root.over) root.over = ""; else toast.shown = false } }
}
