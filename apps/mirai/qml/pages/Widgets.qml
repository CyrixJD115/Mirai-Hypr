import QtQuick
import Rt
import ".."

// The desktop's widgets and those of the Game Bar.
Page {
    id: root
    readonly property var o: Rt.state.things ?? ({ game: false, seen: false, real: true, words: "", desktop: 0, bar: 0, found: 0, compact: true, open: [], groups: [], broken: [], screens: [] })
    readonly property int here: o.game ? o.bar : o.desktop
    property string picked: ""
    property bool browse: false
    readonly property bool shelf: browse || o.seen && here === 0
    property bool busy: false
    Component.onCompleted: look(false)
    function look(again) { busy = true; Rt.call("widgets.look", again).then(() => busy = false, () => busy = false) }
    function find(key) {
        for (let i = 0; i < cards.count; i++) { const c = cards.itemAtIndex(i); if (c?.key === key) return c; const row = c?.find(key); if (row) return row }
        // The search may lead to one in the other place.
        const all = Rt.lists.spots;
        for (let i = 0; i < (all?.count ?? 0); i++) if (all.get(i).key === key && all.get(i).game !== o.game) win.ask("widgets.side", !o.game).then(() => Qt.callLater(win.show, key));
        return null;
    }
    function unfold(key) { picked = key; win.ask("widgets.open", [key, true]).then(() => win.show(key)) }
    function filter(words) { if (words && !o.words) browse = true; win.ask("widgets.filter", words) }

    // ---- which of the two, and where they lie ----
    Item {
        width: parent.width; height: Math.max(sides.height, 32)
        opacity: Look.ramp(0.2, 0.7, root.win.part(1))
        Pills {
            id: sides
            objectName: "sides"
            most: parent.width - tools.width - 12
            of: [[false, `Desktop ${root.o.desktop}`], [true, `Game Bar ${root.o.bar}`]]
            value: root.o.game
            onChosen: game => { root.picked = ""; root.win.ask("widgets.side", game) }
        }
        Row {
            id: tools
            anchors.right: parent.right; spacing: 4
            Press { objectName: "arrange"; symbol: root.o.game ? "sports_esports" : "dashboard_customize"; words: root.width < 620 ? (root.o.game ? "Open it" : "Arrange") : root.o.game ? "Open the Game Bar" : "Arrange on the desktop"; hint: root.o.game ? "Super G" : "Super Shift W"; onClicked: root.win.ask("widgets.arrange") }
        }
    }
    Card {
        a: root.win.part(2)
        gap: 12
        WidgetPlan { id: plan; objectName: "plan"; width: parent.width; win: root.win; o: root.o; picked: root.picked; onPick: key => root.picked = key; onUnfold: key => root.unfold(key) }
        Item {
            width: parent.width; height: Math.max(hint.height, modes.shown ? 30 : 0)
            Words {
                id: hint
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - (modes.shown ? modes.width + 16 : 0); wrapMode: Text.WordWrap; lineHeight: 1.2; font.pixelSize: 11; color: Look.fade(Look.dim, 0.85)
                text: root.o.seen && root.here === 0 ? "Nothing lies here yet. What you add shows up here, to be dragged where it belongs." : !root.o.real && root.o.seen ? "Hyprland does not answer: this screen is made up." : root.o.game && root.o.compact ? "Compact shows them one by one. These places count for Spread, and for those that are pinned." : "Drag one, or use Tab and the arrow keys: a pixel at a time, ten with Shift. Return opens its settings."
            }
            Row {
                id: modes
                readonly property bool shown: root.o.game
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                opacity: shown ? 1 : 0; visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Look.slow } }
                Pills { objectName: "modes"; of: [[true, "Compact"], [false, "Spread"]]; value: root.o.compact; onChosen: v => root.win.set("shell:overlay.compact", v) }
            }
        }
    }

    // ---- looking for one, and adding ----
    Item {
        width: parent.width; height: 40
        opacity: Look.ramp(0.2, 0.7, root.win.part(3))
        Entry {
            id: words
            objectName: "filter"
            width: parent.width - more.width - 12; height: 40
            live: true; size: 14; hint: "Search widgets and their names"
            input.onTextEdited: root.filter(input.text)
            Keys.onEscapePressed: event => { if (input.text) { input.text = ""; root.filter("") } else event.accepted = false }
            // Adding one shows all again, and a new one of yours is looked for.
            readonly property string now: root.o.words
            onNowChanged: if (now !== input.text) input.text = now
        }
        Row {
            id: more
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 4
            Press { objectName: "again"; anchors.verticalCenter: parent.verticalCenter; glyph: "\u{F0450}"; words: root.busy ? "Looking…" : "Look again"; enabled: !root.busy; onClicked: { root.browse = true; root.look(true) } }
            Press { objectName: "browse"; implicitHeight: 40; glyph: root.shelf ? "\u{F0143}" : "\u{F0415}"; words: "Add"; tone: "main"; enabled: root.here > 0 || !root.o.seen; onClicked: root.browse = !root.browse }
        }
    }
    Fold {
        id: fold
        shown: root.shelf
        Loader {
            active: fold.visible
            width: parent.width
            sourceComponent: Card { a: Math.min(fold.a, root.win.part(4)); WidgetShelf { width: parent.width; win: root.win; o: root.o; onAdded: id => { root.browse = false; root.picked = id; Qt.callLater(root.win.show, id) } } }
        }
    }

    // ---- those that are there ----
    Words { visible: root.here > 0 && root.o.found === 0 && root.o.words !== ""; leftPadding: 18; text: root.o.game ? "None of them is in the Game Bar." : "None of them is on the desktop."; color: Look.dim; font.pixelSize: 12 }
    ListView {
        id: cards
        width: parent.width; height: contentHeight
        interactive: false
        spacing: 10
        model: Rt.lists.widgets
        component Go: NumberAnimation { property: "y"; duration: Look.slow; easing.type: Easing.OutCubic }
        component Come: NumberAnimation { property: "opacity"; to: 1; duration: Look.slow }
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Look.slow } }
        remove: Transition { NumberAnimation { property: "opacity"; to: 0; duration: Look.quick } }
        displaced: Transition { Go {} Come {} }
        move: Transition { Go {} Come {} }
        delegate: WidgetCard {
            required property int index
            width: cards.width
            win: root.win
            a: root.win.part(4 + index)
            open: root.o.open.includes(key)
            picked: root.picked === key
            order: root.o.words === "" && root.here > 1
            onToggled: on => { root.picked = on ? key : root.picked; root.win.ask("widgets.open", [key, on]) }
        }
    }

    // ---- one of your own ----
    Card {
        a: root.win.part(6 + cards.count)
        name: "Make your own"
        Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.25; color: Look.dim; font.pixelSize: 11; text: "It begins as a small meter that works. Change Widget.qml and widget.json in its folder: the desktop shows it as you save. To begin from a widget that is there, open it above." }
        Row {
            width: parent.width; spacing: 8
            Entry { id: name; objectName: "own name"; live: true; width: Math.min(320, parent.width - 120); hint: "What it is called"; input.onAccepted: root.make() }
            Press { objectName: "make"; glyph: "\u{F0415}"; words: root.making ? "Making…" : "Make"; enabled: name.input.text.trim() !== "" && !root.making; tone: enabled ? "main" : "quiet"; onClicked: root.make() }
        }
    }
    property bool making: false
    function make() {
        const called = name.input.text;
        if (!called.trim() || making) return;
        making = true;
        win.ask("widgets.make", [called, ""]).then(at => { making = false; if (at) { win.say("Its files are in " + at); name.input.text = ""; browse = true } });
    }
}
