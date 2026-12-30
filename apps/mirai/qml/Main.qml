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
    function old(page) { ask("old", page) }
    /// Something done to the panels. What was only moved a little needs no words.
    function panel(op, quiet) { return ask("panel", op).then(name => { if (name && !quiet && op.do !== "set") say(name + ".", false, op.do === "remove") }) }
    function remove(id) { panel({ do: "remove", id: id }) }
    property var after: null
    function go(name, then) {
        if (name === here.name) { if (then) then(); return }
        after = then ?? null;
        ask("go", name).then(() => arrive());
    }
    /// To what was found: its page, the row, and a light on it.
    function lead(hit) {
        go(hit.go, () => {
            if (hit.pick) { ask("pick", hit.pick).then(() => Qt.callLater(show, hit.row)); return }
            if (hit.row && here.kind === "everything") Rt.call("filter", hit.row.replace(/^hypr:/, "")).then(() => Qt.callLater(show, hit.row));
            else if (hit.row) Qt.callLater(show, hit.row);
        });
    }
    function show(key) {
        const line = key ? body.item?.find(key) : null;
        if (!line) return;
        wait.line = line; wait.restart();
    }
    // Once what was folded away has its height.
    Timer { id: wait; property var line; interval: Look.slow + 30; onTriggered: if (line) { page.reveal(line); line.line.light() } }

    // ---- the page and its arrival: one clock for all of it ----

    property real clock: 1e6
    readonly property real frames: Look.o.fps >= 60 || !Look.o.fps ? 0 : 1000 / Look.o.fps
    readonly property real beat: frames > 0 && clock < 1e6 ? Math.floor(clock / frames) * frames : clock
    function part(i) { return Look.opening ? Math.max(0, Math.min(1, (beat - Math.min(14, i) * Math.min(32, Look.opening * 0.055)) / Look.opening)) : 1 }
    NumberAnimation { id: coming; target: root; property: "clock"; from: 0; to: Look.opening * 1.8; duration: to; onFinished: root.clock = 1e6 }
    function arrive() {
        page.contentY = 0;
        if (Look.opening) coming.restart(); else clock = 1e6;
        if (after) { const then = after; after = null; Qt.callLater(then) }
    }
    Connections {
        target: Rt
        function onSaid(name, data) {
            if (name === "went") root.arrive();
            else if (name === "say") root.say(data, true);
        }
    }
    Component.onCompleted: arrive()

    Backdrop { anchors.fill: parent; pointer: mouse.point.position; near: mouse.hovered }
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
                bare: true
                a: root.part(0)
                width: parent.width; height: head.height
                Column {
                    id: head
                    width: parent.width; spacing: 10
                    Words { caps: true; text: root.here.name; color: Look.second }
                    Words { width: parent.width; text: root.here.large; wrapMode: Text.WordWrap; font { pixelSize: 32; weight: Font.Light } }
                }
                DragHandler { target: null; onActiveChanged: if (active) root.startSystemMove() }
            }
            Loader {
                id: body
                width: parent.width
                sourceComponent: root.here.kind === "panels" ? panels : root.here.kind === "about" ? about : root.here.kind ? rows : null
                Component { id: rows; Rows { win: root } }
                Component { id: panels; PanelsPage { win: root } }
                Component { id: about; About { win: root } }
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

    // ---- over the page ----

    property string over: ""        // find, past
    property string last: ""
    onOverChanged: { if (over) last = over; else body.forceActiveFocus() }
    Item {
        id: modal
        anchors.fill: parent
        property real a: root.over ? 1 : 0
        Behavior on a { NumberAnimation { duration: root.over ? Look.opening * 0.7 : Look.opening * 0.35 } }
        visible: a > 0
        Rectangle { anchors.fill: parent; color: Look.fade(Look.ink, 0.72 * modal.a) }
        MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: root.over = ""; onWheel: {} }
        Frame {
            a: modal.a; solid: 0.94
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(40, (parent.height - height) * 0.42)
            width: Math.min(root.last === "past" ? 620 : 520, parent.width - 40); height: inside.height + 48
            MouseArea { anchors.fill: parent }
            Loader { id: inside; x: 24; y: 24; width: parent.width - 48; active: modal.visible; sourceComponent: root.last === "past" ? past : finder }
            Component { id: finder; Finder { win: root } }
            Component { id: past; Past { win: root } }
        }
    }
    Frame { // what happened
        id: toast
        property string words: ""
        property bool bad: false
        property bool undo: false
        property bool shown: false
        a: shown ? 1 : 0
        Behavior on a { NumberAnimation { duration: Look.opening * 0.7 } }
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
        Timer { id: rest; interval: 5000; onTriggered: toast.shown = false }
    }
    function say(words, bad, undo) { toast.words = words; toast.bad = !!bad; toast.undo = !!undo; toast.shown = true; rest.restart() }

    Shortcut { sequences: ["Ctrl+K", "Ctrl+F"]; onActivated: root.over = root.over === "find" ? "" : "find" }
    Shortcut { sequence: "Ctrl+H"; onActivated: root.over = root.over === "past" ? "" : "past" }
    Shortcut { sequence: "Ctrl+Z"; onActivated: root.step(true) }
    Shortcut { sequences: ["Ctrl+Shift+Z", "Ctrl+Y"]; onActivated: root.step(false) }
    Shortcut { sequence: "Escape"; enabled: root.over !== "" || toast.shown; onActivated: { if (root.over) root.over = ""; else toast.shown = false } }
}
