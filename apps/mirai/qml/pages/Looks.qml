import QtQuick
import Rt
import ".."

// Whole desktops to keep, and to come back to.
Page {
    id: root
    readonly property var names: Rt.state.looks ?? []

    Card {
        a: root.win.part(1)
        Item {
            readonly property bool wrap: width < 480
            width: parent.width; height: wrap ? 80 : 38
            Entry {
                id: title
                objectName: "name"
                live: true; size: 14; implicitHeight: 38
                width: parent.wrap ? parent.width : Math.min(380, parent.width - keep.width - 12)
                hint: "Name it, such as Cosy evening"
                input.maximumLength: 60
                input.Accessible.name: "Name of the look"
                input.onAccepted: root.save()
            }
            Press { id: keep; objectName: "keep"; x: parent.wrap ? 0 : title.width + 12; y: parent.wrap ? 48 : 3; glyph: "\u{F0415}"; words: "Save this desktop"; tone: "main"; enabled: title.input.text.trim() !== ""; onClicked: root.save() }
        }
        Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.25; color: Look.dim; font.pixelSize: 12; text: "Theme, wallpapers, windows, animations, panels, island, sidebars and widgets, all in one. Shortcuts, input and permissions stay as they are." }
    }
    Fold {
        shown: root.names.length === 0
        Note { text: "No looks yet."; more: "Save this desktop before you change much, and come back whenever you like." }
    }
    Tiles {
        wish: 262; least: width > 420 ? 2 : 1
        tall: Math.round((card - 10) * 9 / 16) + 104
        model: Rt.lists.looks
        delegate: Tap {
            id: one
            required property int index
            required property string key
            required property var model
            property real near: hovered || put.hot || bin.hot || activeFocus && one.focusReason !== Qt.MouseFocusReason ? 1 : 0
            Behavior on near { enabled: Look.motion; Lively {} }
            objectName: "look " + key
            activeFocusOnTab: GridView.isCurrentItem || activeFocus
            width: GridView.view.cellWidth - 14; height: GridView.view.cellHeight - 14
            Accessible.name: "Put on " + key
            onActiveFocusChanged: if (activeFocus) GridView.view.currentIndex = index
            onClicked: { if (!activeFocus) forceActiveFocus(Qt.MouseFocusReason); if (!model.gone) root.wear(key) }
            Keys.onDeletePressed: root.remove(key)
            Frame {
                id: frame
                a: root.win.part(2 + one.index)
                width: parent.width; height: parent.height
                y: -4 * one.near
                lit: Math.max(0.75 * one.near, one.activeFocus ? 0.5 : 0)
                Cover { id: cover; x: 5; y: 5; width: parent.width - 10; height: parent.height - 104; file: one.model.cover ?? ""; radius: Look.round(18); within: frame; zoom: 1 + 0.05 * Math.max(0, one.near) }
                Column {
                    x: 15; y: cover.height + 15; width: parent.width - 30; spacing: 4
                    Item {
                        width: parent.width; height: called.height
                        Words { id: called; width: parent.width - dots.width - 10; elide: Text.ElideRight; text: one.key; font.pixelSize: 14 }
                        Row { id: dots; anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 5; Repeater { model: one.model.gone ? 0 : 4; Rectangle { required property int index; width: 9; height: 9; radius: Look.round(5); color: one.model.bits[index] ?? "transparent" } } }
                    }
                    Words { width: parent.width; elide: Text.ElideRight; color: one.model.gone ? Look.danger : Look.dim; font.pixelSize: 11; text: one.model.gone ? "Its theme " + one.model.theme + " is gone" : one.model.theme + " · " + one.model.about }
                }
                Press { id: put; objectName: "wear " + one.key; x: 10; y: parent.height - 41; activeFocusOnTab: one.GridView.isCurrentItem || activeFocus; tone: "main"; words: "Put it on"; enabled: !one.model.gone; Accessible.name: "Put on " + one.key; onClicked: root.wear(one.key) }
                Words { anchors { right: bin.left; rightMargin: 4; left: put.right; leftMargin: 8; verticalCenter: put.verticalCenter } horizontalAlignment: Text.AlignRight; elide: Text.ElideRight; color: Look.fade(Look.dim, 0.7); font.pixelSize: 10; text: Qt.formatDate(new Date(one.model.at * 1000), Qt.locale().dateFormat(Locale.ShortFormat)) }
                Press { id: bin; objectName: "remove " + one.key; anchors { right: parent.right; rightMargin: 10; verticalCenter: put.verticalCenter } activeFocusOnTab: one.GridView.isCurrentItem || activeFocus; tone: hot ? "danger" : "quiet"; glyph: "\u{F0A7A}"; hint: "Into the trash"; Accessible.name: "Remove " + one.key; onClicked: root.remove(one.key) }
            }
        }
    }

    function save() {
        const win = root.win, name = title.input.text.trim();
        if (!name) return;
        const there = names.find(n => n.toLowerCase() === name.toLowerCase());
        const sure = there === undefined ? Promise.resolve(true) : win.confirm({ title: "Replace " + there + "?", text: "There is a look with this name. What is in it now would be lost.", yes: "Replace", danger: true });
        // The one that is there keeps its way of writing it.
        sure.then(yes => yes ? win.ask("looks.save", there ?? name) : null).then(saved => {
            if (!saved) return;
            win.say("Saved " + saved + ".");
            if (title) title.input.text = "";
        });
    }
    function wear(name) { const win = root.win; win.ask("looks.wear", name).then(done => { if (done) win.say("Wearing " + name + ".", false, true) }) }
    function remove(name) { const win = root.win; win.ask("looks.remove", name).then(done => { if (done) win.say(name + " is in the trash.") }) }
}
