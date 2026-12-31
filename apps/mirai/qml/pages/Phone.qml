import QtQuick
import Rt
import ".."

// The phones that KDE Connect sees, and what they can be asked for.
Page {
    id: root
    readonly property var o: Rt.state.phone ?? ({ here: true, known: false, problem: null, busy: false, count: 0 })
    Loader { active: root.o.here; sourceComponent: Watch { win: root.win; name: "phone.watch" } }
    function ask(id, what) { win.ask("phone.ask", [id, what]).then(words => { if (words) win.say(words) }) }
    function send(id, name) {
        win.choose({ title: "Send to " + name }).then(files => { if (files.length) win.ask("phone.file", [id, files[0]]).then(words => { if (words) win.say(words) }) });
    }
    function forget(id, name) {
        win.confirm({ title: "Forget " + name + "?", text: "This computer and the phone do not talk any more, until both agree to it again.", yes: "Forget", danger: true }).then(yes => { if (yes) root.ask(id, "forget") });
    }

    Fold {
        shown: !root.o.here
        Card {
            a: root.win.part(1)
            Missing { win: root.win; program: "KDE Connect"; command: "sudo pacman -Syu kdeconnect"; help: "It lets the phone and this computer share the clipboard, files and notifications over the network at home." }
        }
    }
    Fold {
        shown: root.o.here && root.o.count === 0
        Card {
            a: root.win.part(1)
            Note {
                busy: !root.o.known
                text: !root.o.known ? "Looking…" : root.o.problem ? "KDE Connect does not answer" : "No phone yet"
                more: !root.o.known ? "" : root.o.problem ?? "Install KDE Connect on the phone, open it, and be in the same network. It shows up here by itself."
            }
        }
    }
    Arriving {
        id: phones
        model: Rt.lists.phones
        spacing: 16
        delegate: Frame {
            id: phone
            required property int index
            required property string key
            required property string title
            required property string words
            required property bool near
            required property bool paired
            required property int charge
            required property bool charging
            required property string doing
            readonly property bool can: near && !root.o.busy
            objectName: "phone " + title
            a: root.win.part(1 + index * 2)
            width: ListView.view.width; height: inside.height + 36
            Column {
                id: inside
                x: 18; y: 18; width: parent.width - 36; spacing: 14
                Item {
                    width: parent.width; height: 46
                    Glyph { anchors.verticalCenter: parent.verticalCenter; text: "\u{F011C}"; size: 26; color: phone.near && phone.paired ? Look.accent : Look.dim; Behavior on color { ColorAnimation { duration: Look.slow } } }
                    Column {
                        x: 40; anchors.verticalCenter: parent.verticalCenter; spacing: 4; width: parent.width - x - (charge.visible ? 130 : 0)
                        Words { width: parent.width; elide: Text.ElideRight; text: phone.title; font.pixelSize: 15 }
                        Written { width: parent.width; text: phone.words; color: Look.dim; font.pixelSize: 11 }
                    }
                    Row {
                        id: charge
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 12
                        opacity: phone.charge >= 0 ? 1 : 0; visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: Look.slow } }
                        Words { anchors.verticalCenter: parent.verticalCenter; visible: phone.charging; text: "charging"; color: Look.dim; font.pixelSize: 11 }
                        Ring {
                            width: 46; thick: 2.4; parts: 20
                            property real shown: Math.max(0, phone.charge)
                            Behavior on shown { NumberAnimation { duration: Look.slow * 2; easing.type: Easing.OutCubic } }
                            value: shown / 100; danger: phone.charge < 20 && !phone.charging
                            Accessible.name: "Battery " + phone.charge + "%"
                            Words { mono: true; anchors.centerIn: parent; text: Math.round(parent.shown); font.pixelSize: 13 }
                        }
                    }
                }
                Flow {
                    width: parent.width; spacing: 4
                    Press { objectName: "pair"; visible: !phone.paired; enabled: phone.can; tone: "main"; glyph: "\u{F0415}"; words: phone.doing === "pair" ? "Asking…" : "Pair"; onClicked: root.ask(phone.key, "pair") }
                    Press { objectName: "ring"; visible: phone.paired; enabled: phone.can; glyph: "\u{F009A}"; words: "Ring it"; onClicked: root.ask(phone.key, "ring") }
                    Press { objectName: "clipboard"; visible: phone.paired; enabled: phone.can; glyph: "\u{F018F}"; words: "Send the clipboard"; onClicked: root.ask(phone.key, "clipboard") }
                    Press { objectName: "file"; visible: phone.paired; enabled: phone.can; glyph: "\u{F0214}"; words: phone.doing === "file" ? "Sending…" : "Send a file"; onClicked: root.send(phone.key, phone.title) }
                    Press { objectName: "forget"; visible: phone.paired; enabled: !root.o.busy; glyph: "\u{F0156}"; words: "Forget"; onClicked: root.forget(phone.key, phone.title) }
                }
            }
        }
    }
    Words { visible: root.o.here; leftPadding: 18; width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.25; color: Look.dim; font.pixelSize: 11; opacity: Look.ramp(0.3, 0.9, root.win.part(5)); text: "Notifications from the phone, its files and the rest are set in the phone's app." }
}
