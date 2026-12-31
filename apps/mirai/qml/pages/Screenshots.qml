import QtQuick
import Rt
import ".."

// What Pawprint is at, the last pictures and films, its shortcuts and settings,
// and the languages it reads.
Page {
    id: root
    rows: [settings]
    readonly property var o: Rt.state.shots ?? ({ ways: [], stamp: "", film: null, folder: "", films: "" })
    readonly property var about: Rt.state.shotsAbout
    readonly property bool there: about?.there ?? true
    readonly property var langs: about?.languages ?? ({ all: [], missing: "", get: "", wrong: "" })

    /// Too narrow for words and buttons beside each other.
    readonly property bool tight: width < 560

    property bool looked: false
    function look(all) { Rt.call("shots.look", !!all).then(() => looked = true, e => win.say(e.message, true)) }
    Component.onCompleted: look(true)
    // Something came into the folders, or went.
    readonly property string stamp: o.stamp
    onStampChanged: if (looked) look(false)

    function start(words) { win.ask("shots.start", words) }
    /// A command that answers with what is to be said.
    function told(name, args, undo) { return win.ask(name, args).then(words => { if (words) win.say(words, false, undo) }) }
    function trash(file) { told("shots.trash", file).then(() => look(false)) }

    // ---- the film that is being made ----

    readonly property var film: o.film
    property var last: film         // stays while its place closes
    onFilmChanged: { if (film) last = film; now = Date.now() }
    property real now: Date.now()
    Timer { interval: 1000; repeat: true; running: root.win.active && root.film !== null && !root.film.paused && !root.film.finishing; onTriggered: root.now = Date.now() }
    function span(f) {
        const s = Math.max(0, Math.floor(((f.paused || f.finishing ? f.at : Math.max(now, f.since)) - f.since - f.held) / 1000)), p = n => String(n).padStart(2, "0");
        return (s >= 3600 ? Math.floor(s / 3600) + ":" : "") + p(Math.floor(s / 60) % 60) + ":" + p(s % 60);
    }
    Fold {
        shown: root.film !== null
        Card {
            name: "Now"
            a: root.win.part(1)
            tone: Look.danger
            Field {
                id: reel
                readonly property var f: root.last ?? ({ name: "", since: 0, held: 0, at: 0, paused: false, finishing: false, done: 0 })
                title: f.finishing ? "The film is being made" : f.paused ? "The film is held" : "A film is running"
                help: f.name
                Words { objectName: "film time"; mono: true; anchors.verticalCenter: parent.verticalCenter; rightPadding: 8; font.pixelSize: 20; text: reel.f.finishing ? Math.round(reel.f.done * 100) + "%" : root.span(reel.f); color: reel.f.paused ? Look.dim : Look.danger }
                Press { objectName: "hold"; enabled: !reel.f.finishing; words: root.tight ? "" : reel.f.paused ? "Go on" : "Hold"; hint: !root.tight ? "" : reel.f.paused ? "Go on" : "Hold"; glyph: reel.f.paused ? "\u{F040A}" : "\u{F03E4}"; onClicked: root.win.ask("shots.hold", !root.last.paused) }
                Press { objectName: "end"; enabled: !reel.f.finishing; tone: "danger"; words: root.tight ? "" : "End"; hint: root.tight ? "End" : ""; glyph: "\u{F04DB}"; onClicked: root.told("shots.stop", null) }
            }
        }
    }

    // ---- to begin ----

    Card {
        name: "Pawprint"
        a: root.win.part(1)
        Field {
            visible: root.there
            title: "Pictures and films of the screen"
            help: "Of an area, a window, a panel or a whole screen. Mark them up, copy or keep them, or copy only the words."
            Loader { active: !root.tight; sourceComponent: begin }
        }
        Loader { active: root.tight && root.there; visible: active; sourceComponent: begin }
        Component {
            id: begin
            Row {
                spacing: 6
                Press { objectName: "take"; tone: "main"; glyph: "\u{F0100}"; words: "Picture"; onClicked: root.start([]) }
                Press { objectName: "film"; enabled: root.film === null; glyph: "\u{F0567}"; words: "Film"; onClicked: root.start(["record"]) }
                Press { objectName: "words"; glyph: "\u{F113D}"; words: "Words"; onClicked: root.start(["words"]) }
            }
        }
        Note { visible: !root.there; glyph: "\u{F0100}"; text: "Pawprint is not installed"; more: "Mirai's installer builds it with the other apps: ./install.sh --apps-only" }
    }

    // ---- what there is ----

    Card {
        name: "The last ones"
        a: root.win.part(3)
        gap: 6
        Note {
            visible: grid.count === 0
            busy: !root.looked
            glyph: "\u{F02E9}"
            text: root.looked ? "Nothing yet" : "Looking\u2026"
            more: root.looked ? "Pictures go to " + root.o.folder + ", films to " + root.o.films + "." : ""
        }
        GridView {
            id: grid
            objectName: "gallery"
            readonly property int across: Math.max(2, Math.floor(parent.width / 205))
            property bool open: false
            readonly property int most: open ? count : across * 2
            visible: count > 0
            // The last ones on the right end where the frame's other content does.
            width: parent.width + 12
            height: Math.ceil(Math.min(count, most) / across) * cellHeight
            Behavior on height { enabled: root.looked; NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } }
            clip: true; interactive: false
            cellWidth: Math.floor(width / across); cellHeight: Math.round((cellWidth - 12) * 0.6) + 50
            model: Rt.lists.shotsLast
            add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Look.slow } }
            remove: Transition { NumberAnimation { property: "opacity"; to: 0; duration: Look.quick } }
            displaced: Transition { NumberAnimation { properties: "x,y"; duration: Look.slow; easing.type: Easing.OutCubic } NumberAnimation { property: "opacity"; to: 1; duration: Look.quick } }
            delegate: Item {
                id: tile
                required property int index
                required property string file
                required property string name
                required property string when
                required property string size
                required property string thumb
                required property bool film
                readonly property bool hot: seen.hovered || pic.activeFocus || copy.activeFocus || show.activeFocus || away.activeFocus
                width: grid.cellWidth; height: grid.cellHeight
                enabled: index < grid.most
                HoverHandler { id: seen }
                Tap {
                    id: pic
                    objectName: "shot " + tile.name
                    width: parent.width - 12; height: Math.round(width * 0.6)
                    Accessible.name: (tile.film ? "Film " : "Picture ") + tile.name + ", " + tile.when
                    onClicked: root.win.ask("shots.open", [tile.file, tile.film])
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Delete) { root.trash(tile.file); event.accepted = true }
                        else if (event.matches(StandardKey.Copy)) { root.told("shots.copy", [tile.file, tile.film]); event.accepted = true }
                    }
                    Rectangle { anchors.fill: parent; color: Look.fade(Look.ink, 0.5) }
                    Thumb { anchors { fill: parent; margins: 1 } file: tile.thumb; glyph: tile.film ? "\u{F0567}" : "\u{F02E9}" }
                    Rectangle {
                        anchors.fill: parent; color: "transparent"
                        border { width: 1; color: tile.hot ? Look.accent : Look.fade(Look.line, 0.6) }
                        Behavior on border.color { ColorAnimation { duration: Look.quick } }
                    }
                    Rectangle { // films say so
                        visible: tile.film
                        x: 7; y: 7; width: 24; height: 20; radius: Look.round(6)
                        color: Look.fade(Look.ink, 0.75)
                        Glyph { anchors.centerIn: parent; text: "\u{F040A}"; size: 13 }
                    }
                }
                Rectangle {
                    anchors { right: pic.right; bottom: pic.bottom; margins: 6 }
                    width: acts.width + 6; height: 30
                    radius: Look.round(8)
                    color: Look.fade(Look.ink, 0.86)
                    opacity: tile.hot ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Look.quick } }
                    Row {
                        id: acts
                        anchors.centerIn: parent
                        Press { id: copy; objectName: "copy " + tile.name; glyph: "\u{F018F}"; hint: "Copy"; onClicked: root.told("shots.copy", [tile.file, tile.film]) }
                        Press { id: show; objectName: "folder " + tile.name; glyph: "\u{F0770}"; hint: "Show the folder"; onClicked: root.win.ask("shots.folder", tile.file) }
                        Press { id: away; objectName: "trash " + tile.name; tone: "danger"; glyph: "\u{F0A7A}"; hint: "To the trash"; onClicked: root.trash(tile.file) }
                    }
                }
                Column {
                    y: pic.height + 7; width: pic.width; spacing: 2
                    Words { width: parent.width; text: tile.name; font.pixelSize: 11; elide: Text.ElideMiddle }
                    Words { width: parent.width; text: tile.when + "  \u00B7  " + tile.size; color: Look.dim; font.pixelSize: 10; elide: Text.ElideRight }
                }
            }
        }
        Press { objectName: "more shots"; visible: grid.count > grid.across * 2; glyph: grid.open ? "\u{F0143}" : "\u{F0140}"; words: grid.open ? "Less" : grid.count - grid.across * 2 + " more"; onClicked: grid.open = !grid.open }
    }

    // ---- shortcuts ----

    Card {
        id: ways
        name: "Shortcuts"
        property bool open: false
        readonly property int few: 5
        a: root.win.part(5)
        Repeater {
            model: root.o.ways.length
            Fold {
                id: way
                required property int index
                readonly property var w: root.o.ways[index] ?? ({ name: "", command: "", keys: "", there: true, instead: "", moves: "" })
                shown: index < ways.few || ways.open
                Field {
                    title: way.w.name
                    help: !way.w.instead ? "" : way.w.keys + " is \u201C" + way.w.instead + "\u201D now. " + (way.w.moves ? "That moves to " + way.w.moves + "." : "That would be left without keys.")
                    Press { visible: !way.w.there; objectName: "add " + way.w.command; tone: "main"; glyph: "\u{F0415}"; words: way.w.keys; Accessible.name: "Add " + words; hint: "Add this shortcut"; onClicked: root.told("shots.add", way.w.command, true) }
                    Press { visible: way.w.there; objectName: "keys " + way.w.command; words: way.w.keys; hint: "Change it under Shortcuts"; onClicked: root.win.go("Shortcuts") }
                }
            }
        }
        Press { objectName: "more ways"; visible: root.o.ways.length > ways.few; glyph: ways.open ? "\u{F0143}" : "\u{F0140}"; words: ways.open ? "Less" : root.o.ways.length - ways.few + " more"; onClicked: ways.open = !ways.open }
    }

    Sections { id: settings; win: root.win; from: 6 }

    // ---- reading ----

    Card {
        name: "Reading words"
        a: root.win.part(9)
        Field {
            visible: root.langs.all.length > 0
            title: root.langs.all.join(", ")
            help: "Words are read on this computer, in all of these at once. QR codes need nothing else, bar codes zbar."
        }
        Field {
            objectName: "language"
            visible: root.langs.get !== ""
            title: root.langs.wrong || root.langs.missing + " is not there yet"
            help: "In a terminal: " + root.langs.get
            Press { objectName: "copy command"; glyph: "\u{F018F}"; words: "Copy"; Accessible.name: "Copy the command"; onClicked: { Rt.copy(root.langs.get); root.win.say("Copied.") } }
        }
    }
    Words {
        width: parent.width - 36; x: 18
        opacity: Look.ramp(0.3, 0.8, root.win.part(10))
        text: "Print alone still copies an area at once, without a window; the right mouse button hands it to Pawprint instead. In a terminal and for scripts: pawprint --help."
        color: Look.dim; font.pixelSize: 11; wrapMode: Text.WordWrap; lineHeight: 1.25
    }
}
