import QtQuick
import Rt
import "../den"

// Where everything begins: what to take, how, and what was taken last.
FocusScope {
    id: root
    property var win
    property Studio studio
    readonly property var o: Rt.state.home ?? ({ after: "edit", how: {}, sound: {}, keys: {}, folder: "", films: "" })
    readonly property var can: Rt.state.can ?? ({})
    property string goal: "picture"
    readonly property bool tight: width < 860
    property real a: 0
    focus: true
    Behavior on a { NumberAnimation { duration: Look.opening * 1.6 } }
    function part(i) { return Look.opening ? Math.max(0, Math.min(1, root.a * 1.8 - i * 0.1)) : 1 }
    Component.onCompleted: { win.width = 1040; win.height = 760; a = 1; first.itemAt(0).forceActiveFocus(Qt.OtherFocusReason); look() }
    function look() { Rt.call("recent") }
    Connections { target: Rt; function onSaid(name) { if (name === "look again") root.look() } }
    function set(id, v) { win.latest(id, () => win.ask("choice", [id, v])) }
    function go(what) { Rt.call("start", { goal: goal, what: what }).catch(e => Rt.call("fail", e.message)) }
    function sound(desktop, microphone) { set("pawSound", desktop ? microphone ? "both" : "desktop" : microphone ? "microphone" : "none") }
    Keys.onEscapePressed: win.close()
    Keys.onPressed: event => {
        const w = ({ a: "area", w: "window", p: "panel", s: "screen", d: "desk" })[event.text];
        if (w) go(w); else if (event.text === "f") goal = "film"; else if (event.text === "t") goal = "words"; else if (event.text === "i") goal = "picture"; else return;
        event.accepted = true;
    }

    Pulse { id: pulse; wanted: root.Window.active }
    HoverHandler { id: mouse }
    Backdrop {
        id: behind
        anchors.fill: parent
        pulse: pulse; pointer: mouse.point.position; near: mouse.hovered
        goal: Qt.vector4d(root.width - (root.tight ? 74 : 118), 92 - page.contentY, root.tight ? 30 : 46, 1)
        Component.onCompleted: enter()
    }
    Flickable {
        id: page
        anchors.fill: parent
        contentHeight: all.height + 60
        boundsBehavior: Flickable.StopAtBounds; clip: true
        acceptedButtons: Qt.NoButton
        Column {
            id: all
            x: Math.max(24, (root.width - width) / 2 - 10); y: 30
            width: Math.min(980, root.width - 48)
            spacing: 22
            Frame {
                bare: true; a: root.part(0)
                width: parent.width; height: 74
                DragHandler { target: null; onActiveChanged: if (active) root.Window.window.startSystemMove() }
                Column {
                    spacing: 9
                    Words { caps: true; text: "Pawprint"; color: Look.second }
                    Small { px: 30; font.weight: Font.Light; text: ({ picture: "What do you want to keep?", film: "What do you want to film?", words: "Where are the words?" })[root.goal] }
                }
            }
            Row {
                opacity: root.part(1)
                spacing: 4
                Repeater {
                    model: [["picture", "\u{F0100}", "Picture", "I"], ["film", "\u{F0567}", "Film", "F"], ["words", "\u{F113D}", "Words", "T"]]
                    Press {
                        required property var modelData
                        objectName: "goal " + modelData[0]
                        glyph: modelData[1]; words: modelData[2]
                        enabled: modelData[0] === "picture" || (modelData[0] === "film" ? root.can.film : root.can.words || root.can.codes) !== false
                        tone: root.goal === modelData[0] ? modelData[0] === "film" ? "danger" : "main" : "quiet"
                        Accessible.checkable: true; Accessible.checked: root.goal === modelData[0]
                        onClicked: root.goal = modelData[0]
                    }
                }
            }
            Flow {
                id: tiles
                width: parent.width
                spacing: 12
                readonly property int across: root.tight ? 3 : 5
                Repeater {
                    id: first
                    model: [
                        ["area", "\u{F0A6D}", "Area", "Drag it, over all screens too", "pawprint"],
                        ["window", "\u{F0614}", "Window", "By itself, whole and with its border", ""],
                        ["panel", "\u{F10A9}", "Panel", "The bar, the dock, the island", ""],
                        ["screen", "\u{F0379}", "Screen", "The one in use, at once", "pawprint screen"],
                        ["desk", "\u{F037A}", "All screens", "As they stand beside each other", "pawprint all"]
                    ]
                    Tap {
                        id: tile
                        required property var modelData
                        required property int index
                        objectName: "start " + modelData[0]
                        readonly property string keys: root.goal === "picture" ? root.o.keys?.[modelData[4]] ?? "" : ""
                        width: (tiles.width - (tiles.across - 1) * 12) / tiles.across; height: 148
                        Accessible.name: modelData[2] + ". " + modelData[3]
                        onClicked: root.go(modelData[0])
                        Frame {
                            anchors.fill: parent
                            a: root.part(2 + tile.index); lit: tile.hot ? 1 : 0
                            tone: root.goal === "film" ? Look.danger : Look.accent
                            Column {
                                x: 16; y: 18; width: parent.width - 32; spacing: 9
                                Glyph { text: tile.modelData[1]; size: 32; color: !tile.hot ? Look.fg : root.goal === "film" ? Look.danger : Look.accent; Behavior on color { ColorAnimation { duration: Look.quick } } }
                                Small { text: tile.modelData[2]; px: 15 }
                                Small { width: parent.width; text: tile.modelData[3]; color: Look.dim; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; lineHeight: 1.2 }
                            }
                            Small { anchors { right: parent.right; top: parent.top; margins: 14 } mono: true; px: 10; text: tile.keys; color: Look.fade(Look.dim, 0.75) }
                        }
                    }
                }
            }
            Flow {
                width: parent.width
                spacing: 18
                Card {
                    name: "How"
                    a: root.part(6); width: root.tight ? parent.width : (parent.width - 18) / 2
                    Field { title: "Wait before"; Pills { of: [[0, "No"], [3, "3 s"], [5, "5 s"], [10, "10 s"]]; value: root.o.how?.delay ?? 0; onChosen: v => root.set("pawDelay", v) } }
                    Fold { shown: root.goal !== "film"; Field { title: "With the pointer"; Toggle { objectName: "home pointer"; Accessible.name: "With the pointer"; on: root.o.how?.pointer ?? false; onClicked: root.set("pawPointer", !on) } } }
                    Fold { shown: root.goal === "film"; Field { title: "What is played"; Toggle { objectName: "home desktop"; Accessible.name: "What is played"; on: root.o.sound?.desktop ?? true; onClicked: root.sound(!on, root.o.sound?.microphone ?? false) } } }
                    Fold { shown: root.goal === "film"; Field { title: "The microphone"; Toggle { objectName: "home microphone"; Accessible.name: "The microphone"; on: root.o.sound?.microphone ?? false; onClicked: root.sound(root.o.sound?.desktop ?? true, !on) } } }
                }
                Card {
                    name: root.goal === "film" ? "Films" : "Pictures"
                    a: root.part(7); width: root.tight ? parent.width : (parent.width - 18) / 2
                    Fold { shown: root.goal === "picture"; Field { title: "Then"; Pills { objectName: "after"; of: [["edit", "Edit"], ["ask", "Ask"], ["copy", "Copy"], ["save", "Save"], ["both", "Both"]]; most: 340; value: root.o.after; onChosen: v => root.set("pawAfter", v) } } }
                    Fold { shown: root.goal === "picture"; Field { title: "A window's border"; Toggle { objectName: "home border"; Accessible.name: "A window's border"; on: root.o.how?.border ?? true; onClicked: root.set("pawBorder", !on) } } }
                    Fold { shown: root.goal === "picture"; Field { title: "A window's shadow"; Toggle { objectName: "home shadow"; Accessible.name: "A window's shadow"; on: root.o.how?.shadow ?? false; onClicked: root.set("pawShadow", !on) } } }
                    Fold { shown: root.goal === "words"; Field { title: "Then"; help: root.o.words === "show" ? "With their addresses and codes" : "A short message says so, and no window opens"; Pills { objectName: "words after"; of: [["copy", "Just copy"], ["show", "Copy and show"]]; most: 340; value: root.o.words; onChosen: v => root.set("pawWords", v) } } }
                    Fold { shown: root.goal === "film"; Note { text: root.o.films; more: "It counts to three first. A small pill has its clock, and ends it." } }
                }
            }
            Column {
                width: parent.width; spacing: 10
                opacity: root.part(8)
                Words { leftPadding: 4; caps: true; text: "The last ones"; color: Look.second }
                Note { visible: (Rt.lists.recent?.count ?? 0) === 0; glyph: "\u{F0976}"; text: "Nothing yet"; more: "What you save goes to " + root.o.folder + ", films to " + root.o.films + "." }
                Flow {
                    id: shelf
                    width: parent.width
                    spacing: 10
                    readonly property int across: Math.max(2, Math.floor((width + 10) / 200))
                    add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Look.slow } }
                    move: Transition { NumberAnimation { properties: "x,y"; duration: Look.slow; easing.type: Easing.OutCubic } }
                    Repeater {
                        model: Rt.lists.recent ?? null
                        Tap {
                            id: one
                            required property string file
                            required property string name
                            required property string thumb
                            required property bool film
                            objectName: "recent " + name
                            width: (shelf.width - (shelf.across - 1) * 10) / shelf.across; height: width * 0.62
                            Accessible.name: (film ? "Film " : "Picture ") + name
                            onClicked: Rt.call("open", file)
                            Keys.onDeletePressed: root.trash(one.file, one.name)
                            Frame {
                                anchors.fill: parent; small: true; lit: one.hot || tools.hovered ? 1 : 0
                                Thumb { anchors { fill: parent; margins: 5 } file: one.thumb; glyph: one.film ? "\u{F0230}" : "\u{F0976}" }
                                Rectangle { // its name, on a shade that both light and dark pictures need
                                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 5 }
                                    height: 26; color: Look.fade(Look.ink, 0.78)
                                    opacity: one.hot || tools.hovered ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: Look.quick } }
                                    Small { x: 8; width: parent.width - 16; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideMiddle; text: one.name; px: 10 }
                                }
                                Glyph { visible: one.film; anchors { left: parent.left; top: parent.top; margins: 12 } text: "\u{F040A}"; size: 20; color: Look.fg; style: Text.Outline; styleColor: Look.fade(Look.ink, 0.6) }
                            }
                            Rectangle {
                                anchors { right: parent.right; top: parent.top; margins: 8 }
                                width: row.width; height: 32; radius: Look.round(9); color: Look.fade(Look.ink, 0.82)
                                opacity: one.hot || tools.hovered ? 1 : 0
                                visible: opacity > 0
                                Behavior on opacity { NumberAnimation { duration: Look.quick } }
                                HoverHandler { id: tools }
                                Row {
                                    id: row
                                    Key { objectName: "copy " + one.name; glyph: "\u{F018F}"; words: "Copy"; hint: ""; onClicked: root.win.ask("film.copy", one.file).then(() => root.win.say("Copied")) }
                                    Key { objectName: "folder " + one.name; glyph: "\u{F0DCF}"; words: "Folder"; hint: ""; onClicked: root.win.ask("folder", one.file) }
                                    Key { objectName: "trash " + one.name; glyph: "\u{F0A7A}"; words: "Throw away"; hint: ""; tone: Look.danger; onClicked: root.trash(one.file, one.name) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    function trash(file, name) { win.confirm({ title: "Throw it away?", text: name + " goes to the trash.", yes: "Throw away", no: "Keep it", danger: true }).then(yes => { if (yes) win.ask("trash", file).then(() => look()) }) }
    Key { anchors { right: parent.right; top: parent.top; margins: 10 } width: 34; objectName: "close"; glyph: "\u{F0156}"; words: "Close"; key: "Esc"; onClicked: root.win.close() }
}
