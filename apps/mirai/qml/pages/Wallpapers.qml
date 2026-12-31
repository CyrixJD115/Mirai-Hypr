import QtQuick
import Rt
import ".."

// What is behind it all: the user's own folder and places to find more.
Page {
    id: root
    readonly property var o: Rt.state.walls ?? ({ sources: [], source: "mine", words: "", screens: [], on: "", more: false, count: 0, own: false, folder: "", stale: false })
    readonly property var taking: Rt.state.taking ?? null
    readonly property bool mine: source === "mine"
    /// What is asked for; `o` has what was found.
    property string source: "mine"
    property string words: ""
    property int turn: 1
    property var pending: null
    property string wrong: ""
    rows: [settings]

    Component.onCompleted: {
        source = o.source; words = o.words; find.input.text = words;
        Rt.call("walls.screens").catch(() => {});
        if (o.stale || !o.count) search(1);
    }
    Component.onDestruction: if (pending) Rt.cancel(pending)
    onOChanged: if (o.stale && mine && !pending) search(1)

    function search(page) {
        const mine = pending = Rt.latest("walls.search", { source: source, words: words, page: page }, "walls");
        turn = page;
        wrong = "";
        const done = e => { if (!root || root.pending !== mine) return; root.pending = null; if (e) { root.wrong = e; if (page > 1) root.turn = page - 1 } };
        mine.then(() => done(""), e => done(e.message));
    }
    function from(id) { if (id === source) return; source = id; search(1) }
    function look(text) { words = text; search(1) }
    /// Brings it here if it is far away, then wears it, or makes a theme of it.
    function take(at, theme) {
        const win = root.win;
        if (taking) { win.say("One is still on its way."); return }
        if (theme) { win.studio("walls.take", [at, true]); return }
        win.ask("walls.take", [at, false]).then(done => { if (done) win.say("Wallpaper changed.", false, true) });
    }
    function size(n) { return n < 1e6 ? Math.round(n / 1e3) + " kB" : (n / 1e6).toFixed(n < 1e7 ? 1 : 0) + " MB" }
    function called(at) { const all = at.split(/[\/#]/); return decodeURIComponent(all[all.length - 1]) }

    Card {
        id: ask
        a: root.win.part(1)
        pad: 14; gap: 10
        Item {
            id: first
            readonly property bool wrap: width < from.needed + 250
            width: parent.width
            height: wrap ? from.height + 42 : 32
            Pills {
                id: from
                objectName: "sources"
                anchors.verticalCenter: first.wrap ? undefined : parent.verticalCenter
                most: first.width
                of: root.o.sources.map(s => [s[0], s[1]]); value: root.source
                onChosen: id => root.from(id)
            }
            Entry {
                id: find
                objectName: "words"
                y: first.wrap ? from.height + 10 : 0
                anchors.right: parent.right
                width: first.wrap ? parent.width : Math.min(330, parent.width - from.width - 20)
                // Its own folder answers at once. The others are asked when that is meant.
                live: root.mine
                value: root.words
                hint: root.o.sources.find(s => s[0] === root.source)?.[2] ?? ""
                input.Accessible.name: "Find wallpapers"
                input.onTextEdited: if (root.mine) root.look(input.text)
                input.onAccepted: if (!root.mine && !changed) root.search(1)
                onDone: text => root.look(text)
            }
        }
        Item {
            id: second
            readonly property bool wrap: width < on.needed + own.width + 10
            visible: root.o.screens.length > 1 || root.o.own
            width: parent.width
            height: wrap ? on.height + 38 : 32
            Pills {
                id: on
                objectName: "screens"
                visible: root.o.screens.length > 1
                most: second.width
                of: [["", "All screens"]].concat(root.o.screens.map(s => [s, s])); value: root.o.on
                onChosen: id => root.win.ask("walls.on", id)
            }
            Press { id: own; objectName: "own"; anchors.right: parent.right; y: second.wrap ? on.height + 6 : 0; glyph: "\u{F054C}"; words: "The theme's own"; enabled: root.o.own; onClicked: { const win = root.win; win.ask("walls.own").then(r => win.say("Wallpaper changed.", false, true)) } }
        }
    }

    Fold { // the one on its way
        shown: root.taking !== null
        Frame {
            id: way
            small: true
            width: parent.width; height: 52
            property var t: ({ at: "", here: 0, all: null })
            // It stays readable while it goes.
            Connections { target: root; function onTakingChanged() { if (root.taking) way.t = root.taking } }
            Component.onCompleted: if (root.taking) t = root.taking
            readonly property bool far: /^https:/.test(t.at)
            Words { id: what; x: 18; y: 11; width: Math.max(60, parent.width - much.width - stop.width - 60); elide: Text.ElideMiddle; text: (way.far && way.t.here > 0 && way.t.here === way.t.all ? "Getting it ready: " : "Coming: ") + root.called(way.t.at); font.pixelSize: 12 }
            Words { id: much; objectName: "coming"; anchors { right: stop.left; rightMargin: 14 } y: 11; mono: true; color: Look.dim; font.pixelSize: 11; text: !way.far ? "" : way.t.all ? root.size(way.t.here) + " of " + root.size(way.t.all) : way.t.here ? root.size(way.t.here) : "" }
            Rectangle { x: 18; y: 37; height: 3; radius: 1.5; width: stop.x - 32; color: Look.fade(Look.line, 0.5)
                Rectangle { height: parent.height; radius: 1.5; color: Look.accent; width: parent.width * (way.t.all ? Math.min(1, way.t.here / way.t.all) : 0); Behavior on width { enabled: way.t.here > 0; NumberAnimation { duration: Look.quick } } }
            }
            Press { id: stop; objectName: "stop"; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } glyph: "\u{F0156}"; hint: "Stop"; enabled: way.far; onClicked: Rt.call("walls.stop") }
        }
    }

    Tiles {
        id: grid
        objectName: "found"
        wish: 262; least: width > 420 ? 2 : 1
        tall: Math.round(card * 9 / 16)
        model: Rt.lists.walls
        // What was found before stays until there is something else, only quieter.
        opacity: root.pending && root.turn === 1 && !root.mine ? 0.4 : 1
        Behavior on opacity { NumberAnimation { duration: Look.slow } }
        delegate: Picture {
            id: one
            required index
            required property string at
            required property string small
            required property string about
            required property bool live
            required property bool far
            required property bool worn
            readonly property bool coming: root.taking?.at === at
            objectName: "wall " + index
            activeFocusOnTab: GridView.isCurrentItem || activeFocus
            width: GridView.view.cellWidth - 14; height: GridView.view.cellHeight - 14
            file: small
            on: worn
            busy: coming || paint.activeFocus || paint.hovered
            a: root.win.part(2 + Math.min(index, 12))
            Accessible.role: Accessible.RadioButton
            Accessible.name: about + (live ? ", moving" : "") + (worn ? ", worn" : "")
            onClicked: root.take(at, false)
            Rectangle {
                x: 7; y: 7; visible: one.live
                width: tag.implicitWidth + 16; height: 20; radius: Look.round(10); color: Look.fade(Look.ink, 0.78)
                Words { id: tag; anchors.centerIn: parent; text: "live"; font.pixelSize: 10; color: Look.accent }
            }
            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 34
                bottomLeftRadius: Look.round(12); bottomRightRadius: bottomLeftRadius
                color: Look.fade(Look.ink, 0.8)
                opacity: one.near
                Words { anchors { left: parent.left; leftMargin: 11; right: paint.left; rightMargin: 6; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; text: one.coming ? "Coming…" : one.about; font.pixelSize: 11 }
                Press { id: paint; objectName: "theme of " + one.index; activeFocusOnTab: one.GridView.isCurrentItem || activeFocus; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } glyph: "\u{F03D8}"; hint: "Make a theme of it"; onClicked: root.take(one.at, true) }
            }
        }
    }

    Note {
        objectName: "note"
        visible: text !== ""
        busy: root.pending !== null
        glyph: root.wrong ? "\u{F0026}" : ""
        text: root.pending ? (root.mine || root.turn > 1 && grid.count > 0 && !root.o.more ? "" : "Looking…")
            : root.wrong ? "It did not answer." : grid.count > 0 ? "" : root.mine && !root.words ? "Nothing here yet." : "Nothing found."
        more: root.pending ? "" : root.wrong ? root.wrong.charAt(0).toUpperCase() + root.wrong.slice(1)
            : grid.count > 0 ? "" : root.mine && !root.words ? "Put pictures or videos in " + root.o.folder + ", or look on the other tabs."
            : root.mine ? "Nothing in " + root.o.folder + " is called that." : "Fewer or simpler words find more."
    }
    Flow {
        width: parent.width; spacing: 6
        opacity: Look.ramp(0.2, 0.9, root.win.part(5))
        Press { objectName: "more"; visible: root.o.more && !root.mine; enabled: !root.pending; tone: "main"; glyph: "\u{F0140}"; words: "More"; onClicked: root.search(root.turn + 1) }
        Press { objectName: "again"; visible: root.wrong !== ""; glyph: "\u{F0450}"; words: "Try again"; onClicked: root.search(root.turn) }
        Press { objectName: "file"; glyph: "\u{F087C}"; words: "Another file"; onClicked: root.pick() }
        Press { objectName: "folder"; glyph: "\u{F024B}"; words: "Open my folder"; onClicked: root.win.ask("walls.folder") }
    }
    Sections { id: settings; win: root.win; from: 6 }

    function pick() {
        win.choose({ title: "Choose a wallpaper", filters: [["Pictures and videos", ["png", "jpg", "jpeg", "webp", "gif", "mp4", "webm", "mkv"]]] }).then(all => { if (all.length && root) root.take(all[0], false) });
    }
}
