import QtQuick
import Rt
import ".."

// A way back: the backups along a line, the newest first.
Page {
    id: root
    rows: [every]
    /// What is being done, and with which.
    property string busy: ""
    property int most: 20
    function make() {
        busy = "make";
        win.ask("backups.make").then(name => { busy = ""; if (name) win.say("Your desktop is saved as " + name + ".") });
    }
    function back(name, when, why) {
        win.confirm({ title: "Go back to " + when + "?", text: "Your themes, widgets, looks and settings become as they were then, and the bar and panels start again. How it is now is kept as a backup too, so you can come back.", yes: "Put it back", glyph: "\u{F054C}", danger: true }).then(yes => {
            if (!yes) return;
            busy = name;
            win.ask("backups.restore", name).then(done => { busy = ""; if (done !== null) win.say("Your desktop is back as it was then. What was there a moment ago is a backup too.") });
        });
    }
    Card {
        a: root.win.part(1)
        Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.3; color: Look.dim; text: "Everything Den, Hyprland and the shell know about your desktop, with your themes, widgets and looks. Not your files, and not Lupus Guard's codes." }
        Item {
            width: parent.width; height: 34
            Words { objectName: "folder"; anchors.verticalCenter: parent.verticalCenter; width: parent.width - make.width - 16; mono: true; font.pixelSize: 11; elide: Text.ElideMiddle; text: Rt.state.backupsAt ?? ""; color: Look.dim }
            Press { id: make; objectName: "back up"; anchors { right: parent.right; verticalCenter: parent.verticalCenter } enabled: !root.busy; words: root.busy === "make" ? "Backing up…" : "Back up now"; glyph: "\u{F0415}"; tone: "main"; onClicked: root.make() }
        }
    }
    Sections { id: every; win: root.win; from: 2 }
    Card {
        id: past
        name: list.count === 1 ? "One backup" : list.count ? list.count + " backups" : "Backups"
        a: root.win.part(4)
        gap: 0
        Note { visible: list.count === 0; text: "There is no backup yet."; more: "The first one is a click away, and the switch above makes one every day." }
        Item {
            width: parent.width
            height: list.height
            clip: true
            Rectangle { x: 5; y: 24; width: 1; height: Math.max(0, list.height - 48); visible: list.count > 1; color: Look.fade(Look.line, 0.7) }
            KeyedList {
                id: list
                objectName: "backups"
                model: Rt.lists.backups
                delegate: Item {
                    id: one
                    required property var model
                    required property int index
                    readonly property bool shown: index < root.most
                    readonly property bool mine: root.busy === model.name
                    visible: shown
                    width: ListView.view.width; height: shown ? 48 : 0
                    HoverHandler { id: over }
                    Rectangle { // its place on the line
                        readonly property bool bright: one.index === 0 || over.hovered || put.activeFocus || one.mine
                        property real large: bright ? 11 : 7
                        x: 5.5 - width / 2; anchors.verticalCenter: parent.verticalCenter
                        width: large; height: large; radius: Look.round(6); rotation: Look.hologram ? 45 : 0
                        color: bright ? Look.accent : Look.mix(Look.bg, Look.dim, 0.7)
                        Behavior on large { NumberAnimation { duration: Look.quick } }
                        Behavior on color { ColorAnimation { duration: Look.quick } }
                    }
                    Column {
                        x: 30; anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x - size.width - put.width - 30; spacing: 3
                        Words { width: parent.width; elide: Text.ElideRight; text: one.model.when.charAt(0).toUpperCase() + one.model.when.slice(1); font.pixelSize: 14 }
                        Words { width: parent.width; elide: Text.ElideRight; text: one.mine ? "Putting it back…" : one.model.why; color: one.mine ? Look.accent : Look.dim; font.pixelSize: 11 }
                    }
                    Words { id: size; anchors { right: put.left; rightMargin: 14; verticalCenter: parent.verticalCenter } mono: true; text: one.model.size; color: Look.dim; font.pixelSize: 12 }
                    Press { id: put; objectName: "put back " + one.model.name; anchors { right: parent.right; verticalCenter: parent.verticalCenter } enabled: !root.busy; words: "Put it back"; glyph: "\u{F054C}"; onClicked: root.back(one.model.name, one.model.when, one.model.why) }
                }
            }
        }
        Press { visible: list.count > root.most; objectName: "more"; glyph: "\u{F0140}"; words: (list.count - root.most) + " more"; onClicked: root.most += 40 }
    }
}
