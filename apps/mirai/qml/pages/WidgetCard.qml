import QtQuick
import Rt
import ".."

// One widget. All of its options open right here.
Frame {
    id: root
    property var win
    required property string key
    required property string kind
    required property string title
    required property string symbol
    required property string place
    required property bool game
    required property bool pin
    required property bool away
    required property bool first
    required property bool last
    required property string problem
    required property bool whole        // its files are fine
    property bool open: false
    property bool picked: false
    property bool order: true           // arrows make sense: all of them are there
    signal toggled(bool on)
    lit: pulse > 0 ? 1 : open || picked ? 0.35 : head.hot ? 0.3 : 0
    height: head.height + wrong.height + fold.height
    readonly property Item line: root
    property real pulse: 0
    NumberAnimation { id: glow; target: root; property: "pulse"; from: 1; to: 0; duration: 1400 }
    function light() { glow.restart() }
    function set(key, value) { const id = root.key; win.latest(`widget ${id} ${key}`, () => win.ask("widgets.set", [id, key, value])) }
    // The card may be gone before the answer is there.
    function remove() { const w = win, t = title; w.ask("widgets.remove", key).then(r => { if (r !== null) w.say(`${t} removed.`, false, true) }) }
    function find(key) { for (let i = 0; i < (inside.item?.groups.count ?? 0); i++) { const r = inside.item.groups.itemAt(i).find(key); if (r) return r } return null }

    Tap {
        id: head
        objectName: "widget " + root.key
        width: parent.width; height: 58
        Accessible.name: `${root.title}, ${root.place}`
        onClicked: root.toggled(!root.open)
        Glyph { id: arrow; x: 18; anchors.verticalCenter: parent.verticalCenter; text: "\u{F0142}"; size: 18; color: head.hot || root.open ? Look.accent : Look.dim; rotation: root.open ? 90 : 0; Behavior on rotation { NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } } }
        Text { id: sign; anchors { left: arrow.right; leftMargin: 12; verticalCenter: parent.verticalCenter } width: 24; text: root.symbol; color: root.open ? Look.accent : Look.second; font { family: Look.symbols; pixelSize: 22 } Behavior on color { ColorAnimation { duration: Look.quick } } }
        Column {
            anchors { left: sign.right; leftMargin: 12; right: ends.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            spacing: 3
            Words { width: parent.width; elide: Text.ElideRight; text: root.title; font.pixelSize: 15; color: root.open ? Look.accent : Look.fg; Behavior on color { ColorAnimation { duration: Look.quick } } }
            Words { width: parent.width; elide: Text.ElideRight; text: `${root.key} · ${root.place}`; color: Look.dim; font.pixelSize: 11 }
        }
        Row {
            id: ends
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            spacing: 2
            Press {
                visible: root.game
                objectName: "quick " + root.key
                words: root.away ? "Show" : root.pin ? "Unpin" : "Pin"; tone: root.away || root.pin ? "main" : "quiet"
                hint: root.away ? "It is hidden in spread view" : root.pin ? "It stays over the game" : "Let it stay over the game"
                onClicked: if (root.away) root.set("away", false); else root.set("pin", !root.pin)
            }
            Press { visible: root.order; objectName: "up " + root.key; anchors.verticalCenter: parent.verticalCenter; glyph: "\u{F0143}"; enabled: !root.first; hint: root.game ? "Earlier in the Game Bar" : "One layer up"; onClicked: root.win.ask("widgets.move", [root.key, true]) }
            Press { visible: root.order; objectName: "down " + root.key; anchors.verticalCenter: parent.verticalCenter; glyph: "\u{F0140}"; enabled: !root.last; hint: root.game ? "Later in the Game Bar" : "One layer down"; onClicked: root.win.ask("widgets.move", [root.key, false]) }
            Press { objectName: "remove " + root.key; anchors.verticalCenter: parent.verticalCenter; glyph: "\u{F0A7A}"; tone: hot ? "danger" : "quiet"; hint: "Remove it"; Accessible.name: "Remove " + root.title; onClicked: root.remove() }
        }
    }
    Fold {
        id: wrong
        y: head.height
        shown: root.problem !== ""
        Words { x: 20; width: parent.width - 40; bottomPadding: 12; wrapMode: Text.WrapAtWordBoundaryOrAnywhere; text: root.problem; color: Look.danger; font.pixelSize: 12 }
    }
    Fold {
        id: fold
        y: head.height + wrong.height
        // The settings come a moment after they are asked for. It opens with them.
        shown: root.open && !!Rt.state.details?.[root.key]
        Loader {
            id: inside
            active: fold.visible
            width: parent.width
            sourceComponent: Column {
                id: all
                property alias groups: groups
                property bool making: false
                // What was there stays while it folds away.
                property var sections: []
                readonly property var now: Rt.state.details?.[root.key]
                onNowChanged: if (now) sections = now
                Component.onCompleted: if (now) sections = now
                spacing: 4
                bottomPadding: 12
                Flow {
                    x: 10; width: parent.width - 20; spacing: 2
                    Press { objectName: "duplicate"; glyph: "\u{F018F}"; words: "Duplicate"; enabled: root.whole; onClicked: root.win.ask("widgets.copy", [root.key, false]) }
                    Press { objectName: "across"; symbol: root.game ? "desktop_windows" : "sports_esports"; words: root.game ? "Copy to desktop" : "Copy to Game Bar"; enabled: root.whole; onClicked: root.win.ask("widgets.copy", [root.key, true]) }
                    Press { objectName: "fork"; glyph: all.making ? "\u{F0143}" : "\u{F03EB}"; words: "Make it my own"; hint: "A widget of yours, with its files"; enabled: root.whole; onClicked: { all.making = !all.making; if (all.making) name.input.forceActiveFocus() } }
                    Press { objectName: "folder"; glyph: "\u{F024B}"; words: "Its folder"; enabled: root.whole || root.problem !== ""; onClicked: root.win.ask("widgets.folder", root.kind) }
                }
                Fold {
                    shown: all.making
                    Field {
                        x: 18; width: parent.width - 36
                        title: "Its name"; help: "This one stays as it is. The new one is in the list to add."
                        Entry { id: name; objectName: "fork name"; live: true; width: Math.min(280, root.width - 330); hint: `My ${root.title.toLowerCase()}`; input.onAccepted: make.clicked() }
                        Press { id: make; objectName: "fork it"; words: "Make it"; enabled: name.input.text.trim() !== ""; tone: "main"; onClicked: if (enabled) root.win.ask("widgets.make", [name.input.text, root.kind]).then(at => { if (at) { root.win.say("Its files are in " + at); all.making = false; name.input.text = "" } }) }
                    }
                }
                Repeater {
                    id: groups
                    model: all.sections.length
                    Column {
                        id: group
                        required property int index
                        readonly property var it: all.sections[index] ?? { name: "", rows: [] }
                        function find(key) { for (let i = 0; i < lines.count; i++) if (lines.itemAt(i)?.key === key) return lines.itemAt(i); return null }
                        width: all.width
                        Words { leftPadding: 18; topPadding: 10; bottomPadding: 2; caps: true; text: group.it.name; color: Look.second }
                        Repeater {
                            id: lines
                            model: group.it.rows.length
                            Fold {
                                id: line
                                required property int index
                                readonly property var s: group.it.rows[index] ?? { key: "", shown: false }
                                readonly property string key: s.key
                                readonly property alias line: one
                                shown: s.shown === true
                                Line {
                                    id: one
                                    s: line.s; v: line.s.v; changed: line.s.set === true
                                    onChosen: value => root.set(line.key === "own tone" ? "tone" : line.key, value)
                                    onReset: root.set(line.key, null)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
