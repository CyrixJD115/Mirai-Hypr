import QtQuick
import Rt
import ".."

// Every shortcut, by what it is for. Those on the same keys stand out.
Page {
    id: root
    readonly property var o: Rt.state.binds ?? ({ all: 0, found: 0, twice: [], words: "" })
    property string open: ""            // the one that gets new keys
    property bool making: false
    function find(key) {
        for (let i = 0; i < groups.count; i++) { const row = groups.itemAtIndex(i)?.find(key); if (row) return row }
        return null;
    }
    function kind(name) { make(true); maker.item.pick(name) }
    function make(on) { making = on; if (on) { open = ""; maker.active = true; maker.item.begin() } }

    Item {
        width: parent.width; height: 40
        opacity: Look.ramp(0.2, 0.7, root.win.part(1))
        Entry {
            objectName: "filter"
            width: parent.width - fresh.width - 12; height: 40
            live: true; size: 14; hint: "terminal, workspace, super + q…"
            input.onTextEdited: root.win.ask("keys.filter", input.text)
            Keys.onEscapePressed: event => { if (input.text) { input.text = ""; root.win.ask("keys.filter", "") } else event.accepted = false }
        }
        Press { id: fresh; objectName: "new"; anchors { right: parent.right; verticalCenter: parent.verticalCenter } implicitHeight: 40; words: "New"; glyph: root.making ? "\u{F0143}" : "\u{F0415}"; tone: "main"; onClicked: root.make(!root.making) }
    }
    Fold {
        id: fold
        shown: root.making
        onVisibleChanged: if (!visible) maker.active = false
        Loader {
            id: maker
            active: false
            width: parent.width
            sourceComponent: Card {
                a: fold.a
                lit: 0.4
                function begin() { form.begin() }
                function pick(name) { form.pick(name) }
                KeyMaker { id: form; width: parent.width; win: root.win; onGone: root.make(false); onMade: key => { root.make(false); Qt.callLater(root.win.show, key) } }
            }
        }
    }
    Words {
        objectName: "clash"
        visible: root.o.twice.length > 0 && !root.o.words
        width: parent.width; leftPadding: 18; color: Look.danger; font.pixelSize: 12; wrapMode: Text.WordWrap; lineHeight: 1.3
        text: root.o.twice.slice(0, 3).map(t => `“${t[0]}” and “${t[1]}” are both on ${t[2]}. Only one of them can work.`).join("\n") + (root.o.twice.length > 3 ? `\nand ${root.o.twice.length - 3} more` : "")
        opacity: Look.ramp(0.2, 0.7, root.win.part(1))
    }
    Card {
        visible: root.o.all === 0
        a: root.win.part(2)
        Note { glyph: "\u{F030C}"; text: "There are no shortcuts here"; more: "Hyprland uses what stands in its own files. You can begin with those that come with the desktop, and change them here." }
        Press { objectName: "usual"; words: "Use the usual ones"; tone: "main"; onClicked: root.win.ask("keys.usual") }
    }
    Note { visible: root.o.all > 0 && root.o.found === 0; text: "Nothing by that name, and nothing on such keys." }

    component Go: NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic }
    component Rows: ListView {
        interactive: false
        height: contentHeight
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Look.slow } }
        remove: Transition { NumberAnimation { property: "opacity"; to: 0; duration: Look.quick } }
        displaced: Transition { Go { property: "y" } NumberAnimation { property: "opacity"; to: 1; duration: Look.quick } }
        move: Transition { Go { property: "y" } }
    }
    Rows {
        id: groups
        width: parent.width
        spacing: 20
        model: Rt.lists.shortcuts
        delegate: Column {
            id: group
            required property int index
            required property string key
            required property int n
            readonly property real a: root.win.part(2 + index)
            function find(key) { for (let i = 0; i < rows.count; i++) if (rows.itemAtIndex(i)?.key === key) return rows.itemAtIndex(i); return null }
            width: groups.width; spacing: 9
            Words { leftPadding: 18; caps: true; text: group.key; color: Look.second; opacity: Look.ramp(0.3, 0.8, group.a) }
            Frame {
                a: group.a
                width: parent.width; height: tall + more + 14
                // Fewer or more of them: it follows. What opens inside brings its own pace.
                property real tall: group.n * 38
                readonly property real more: rows.contentHeight - rows.count * 38
                Behavior on tall { Go {} }
                Rows {
                    id: rows
                    x: 7; y: 7; width: parent.width - 14
                    model: Rt.lists["keys " + group.key]
                    delegate: KeyRow {
                        width: rows.width
                        win: root.win
                        open: root.open === key; later: group.index > 1
                        onRecord: { root.make(false); root.open = open ? "" : key }
                        onClosed: if (open) root.open = ""
                    }
                }
            }
        }
    }
}
