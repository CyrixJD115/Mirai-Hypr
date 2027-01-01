import QtQuick
import Rt
import "../den"

// One program, several windows: over the screens to choose, and this one for
// everything that comes after it.
Window {
    id: root
    /// As large as what is in it needs: words are few, a picture is not.
    readonly property size fit: ({ words: Qt.size(760, 520), home: Qt.size(1040, 780), ask: Qt.size(1040, 700), film: Qt.size(1040, 780) })[mode] ?? Qt.size(1200, 800)
    width: fit.width; height: fit.height
    minimumWidth: 720; minimumHeight: 480
    title: "Pawprint"
    color: Look.ink
    readonly property string mode: Rt.state.mode ?? ""
    /// A test has everything in this window.
    readonly property bool inside: Rt.state.inside ?? false
    readonly property bool choosing: mode === "choose" && !over
    property bool over: false       // it was chosen, or left
    visible: mode !== "" && (inside || !["choose", "filming"].includes(mode))
    onModeChanged: { if (mode === "choose") { over = false; chooser.leaving = false } }

    Item { id: card; Binding { target: Look; property: "effects"; value: root.inside || !root.visible ? Qt.platform.pluginName !== "offscreen" : card.GraphicsInfo.api !== GraphicsInfo.Software } }

    // ---- what the others may ask for ----

    /// A command; what it refuses is said.
    function ask(name, args) { return Rt.call(name, args).catch(e => { say(e.message, true); return null }) }
    // While something is dragged only the latest counts.
    property var underway: ({})
    function latest(key, send) {
        if (key in underway) { underway[key] = send; return }
        underway[key] = null;
        const next = () => { const more = underway[key]; delete underway[key]; if (more) latest(key, more) };
        send().then(next, next);
    }
    signal said(string words, bool bad)
    function say(words, bad) { said(words, bad ?? false) }

    // ---- to choose ----

    property alias chooser: chooser
    property alias studio: studio
    Studio { id: studio; win: root; unit: root.mode === "choose" ? chooser.fine : 1 }
    Chooser { id: chooser; win: root; studio: root.studio }
    /// The screens go back to what they show, then it happens.
    function taken(args) { after.args = args; after.interval = Look.quick + 20; after.restart() }
    function gone() { after.args = null; after.interval = Look.quick + 20; after.restart() }
    Timer {
        id: after
        property var args: null
        onTriggered: {
            studio.tool = ""; studio.flush();
            root.over = true;
            if (!args) { Rt.call("quit"); return }
            if (args.act === "film") { reel.begin(args); return }
            Rt.call("take", args).catch(e => Rt.call("fail", e.message));
        }
    }
    /// The first frame is there. What it can do without comes after it.
    property bool drawn: false
    Component { id: shade; Shade { anchors.fill: parent; win: root; chooser: root.chooser; studio: root.studio } }
    // They are there before the pictures are, see-through and out of reach, so that the
    // graphics card is ready by then. What is open below stays as it is.
    Instantiator {
        active: !root.inside && !root.over && (root.mode === "choose" || root.mode === "")
        model: chooser.still.screens.length
        delegate: Item {
            id: one
            required property int index
            property var window: null
            property var content: null
            property int frames: 0
            Component.onCompleted: {
                let make = Qt.createComponent("ShadeLayer.qml");
                if (make.status === Component.Error) make = Qt.createComponent("ShadePlain.qml");
                window = make.createObject(null, { name: chooser.still.screens[index].name });
                content = shade.createObject(window.contentItem, { screen: Qt.binding(() => chooser.still.screens[one.index]) });
                window.awake = Qt.binding(() => root.choosing && one.content.ready);
                window.wanted = Qt.binding(() => !root.over);
                drawn.target = window;
            }
            Component.onDestruction: window?.destroy()
            Connections { id: drawn; target: null; function onFrameSwapped() { if (one.window.awake && ++one.frames === 2) { drawn.target = null; root.drawn = true; Rt.call("drawn") } } }
        }
    }
    Image { asynchronous: true; visible: false; source: "qrc:/art/pawprint.png"; sourceSize: Qt.size(1, 1) } // Qt gets to know its picture formats meanwhile
    Loader {
        focus: root.mode === "choose"
        active: root.inside && root.mode === "choose"
        visible: root.choosing
        Component.onCompleted: { if (root.inside) { root.width = Qt.binding(() => root.mode === "choose" ? chooser.still.all.w : root.fit.width); root.height = Qt.binding(() => root.mode === "choose" ? chooser.still.all.h : root.fit.height) } }
        sourceComponent: Item {
            objectName: "desk"
            focus: true
            Component.onCompleted: root.drawn = true
            Repeater {
                model: chooser.still.screens.length
                Shade { required property int index; screen: chooser.still.screens[index]; win: root; chooser: root.chooser; studio: root.studio; x: screen.x - chooser.still.all.x; y: screen.y - chooser.still.all.y; width: screen.w; height: screen.h; focus: screen.focused }
            }
        }
    }

    // ---- to film ----

    property alias reel: reel
    Filming { id: reel; win: root }
    readonly property bool filming: reel.counting || reel.starting || mode === "filming"
    /// With layers, or without them.
    function make(name, props) {
        let c = Qt.createComponent(name + "Layer.qml");
        if (c.status === Component.Error) c = Qt.createComponent(name + "Plain.qml");
        return c.status === Component.Ready ? c.createObject(null, props) : null;
    }
    Component { id: rim; Rim { anchors.fill: parent; reel: root.reel } }
    Component { id: pill; Pill { reel: root.reel; win: root } }
    Instantiator {
        active: root.filming && !root.inside
        model: chooser.still.screens.length
        delegate: Item {
            id: edge
            required property int index
            property var window: null
            Component.onCompleted: {
                const s = chooser.still.screens[index];
                window = root.make("Rim", { name: s.name });
                if (!window) return;
                const r = rim.createObject(window.contentItem, { screen: s });
                window.visible = Qt.binding(() => r.touched && (!r.whole || reel.counting));
            }
            Component.onDestruction: if (window) { window.visible = false; window.destroy() }
        }
    }
    Instantiator {
        active: root.filming && !root.inside && reel.at !== null
        delegate: Item {
            property var window: null
            Component.onCompleted: {
                window = root.make("Pill", { name: reel.at.screen, edge: reel.at.edge, off: reel.at.off, room: Qt.binding(() => reel.pill), keys: Qt.binding(() => reel.counting) });
                pill.createObject(window.contentItem.children[0], {});
                window.visible = true;
            }
            Component.onDestruction: if (window) { window.room = window.room; window.keys = false; window.destroy() }
        }
    }
    Loader {
        active: root.inside && root.filming
        focus: active
        anchors.fill: parent
        sourceComponent: Item {
            objectName: "filming"
            Repeater { model: chooser.still.screens.length; Rim { required property int index; screen: chooser.still.screens[index]; reel: root.reel; x: screen.x - chooser.still.all.x; y: screen.y - chooser.still.all.y; width: screen.w; height: screen.h } }
            Pill {
                readonly property var s: chooser.still.screens.find(s => s.name === reel.at?.screen) ?? null
                visible: s !== null
                reel: root.reel; win: root
                x: (s?.x ?? 0) - chooser.still.all.x + ((s?.w ?? 0) - width) / 2; y: (s?.y ?? 0) - chooser.still.all.y + (reel.at?.edge === "top" ? reel.at.off : (s?.h ?? 0) - height - (reel.at?.off ?? 0))
            }
        }
    }

    // ---- the picture, its words, the film, the beginning ----

    Item {
        id: stage
        anchors.fill: parent
        enabled: root.modal === ""
        Loader {
            id: page
            objectName: "page"
            anchors.fill: parent
            focus: root.mode !== "choose"
            readonly property string what: ({ edit: "Editor", words: "Reading", ask: "Then", film: "Reel", home: "Start" })[root.mode] ?? ""
            onWhatChanged: if (what) setSource(what + ".qml", { win: root, studio: studio }); else source = ""
            Component.onCompleted: if (what) setSource(what + ".qml", { win: root, studio: studio })
        }
    }
    readonly property var here: page.item

    /// Over the window: ask, found.
    property string modal: ""
    property var found: null
    property var question: null
    property var asker: null
    /// { title, text, yes, no, danger }. Promises an answer.
    function confirm(q) { answer(false); return new Promise(done => { question = q; asker = done; modal = "ask" }) }
    function answer(yes) { const done = asker; asker = null; if (modal === "ask") modal = ""; if (done) done(yes) }
    onModalChanged: { if (modal !== "ask") answer(false); if (!modal) here?.forceActiveFocus() }
    Modal {
        id: over_
        win: root
        over: root.modal
        onOverChanged: if (!over && root.modal) root.modal = ""
        wide: what === "found" ? 620 : 440
        Loader {
            width: parent?.width ?? 0
            sourceComponent: over_.what === "found" ? words : asked
            Component { id: asked; Ask { win: root } }
            Component { id: words; Wording { win: root; found: root.found; busy: root.found === null } }
        }
    }
    Shortcut { sequence: "Escape"; enabled: root.modal !== ""; onActivated: root.modal = "" }
    Toast { win: root; enabled: root.visible; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 70 } }

    /// The desktop's own dialog. A test puts its own answer here.
    property var choose: q => Rt.call("choose", q).catch(e => { say(e.message, true); return [] })

    // Marks that are nowhere else yet are not thrown away without a word.
    property bool leaving: false
    function leave() { leaving = true; studio.flush(); Rt.call("quit") }
    onClosing: event => {
        if (leaving || !["edit", "ask"].includes(mode) || !(Rt.state.sheet?.unsaved ?? false)) { studio.flush(); return }
        event.accepted = false;
        confirm({ title: "Throw the marks away?", text: "The picture was neither copied nor saved since you changed it.", yes: "Throw away", no: "Keep working", danger: true }).then(yes => { if (yes) leave() });
    }

    // ---- another theme goes over it as one wave ----

    readonly property var wanted: Rt.state.look
    property Wave wave: null
    onWantedChanged: {
        const same = ["colors", "logo"].every(k => JSON.stringify(Look.o[k]) === JSON.stringify(wanted[k]));
        if (wave && !wave.begun) return;
        if (same || !wanted.motion || !Look.motion || !Look.effects || !root.visible || root.mode === "choose") { Look.o = wanted; return }
        const before = wave;
        if (before) before.parent = stage;
        const next = wave = waves.createObject(root.contentItem, { from: stage, origin: Qt.point(root.width / 2, root.height / 2) });
        next.taken.connect(() => { before?.destroy(); Look.o = root.wanted });
    }
    Component { id: waves; Wave { z: 9 } }
    Component.onCompleted: { Look.o = wanted ?? ({}); Rt.call("time", "QML there") }
}
