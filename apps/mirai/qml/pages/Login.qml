import QtQuick
import Rt
import ".."

// Signing in and locking, the picture while starting and the boot menu. What belongs
// to the system is a draft until it is used, which asks for the password.
Page {
    id: root
    rows: [lock]
    readonly property var o: Rt.state.login ?? null
    readonly property string busy: o?.busy ?? ""
    readonly property var login: o?.login ?? ({ theme: "", now: "", changed: false, options: [], colors: [] })
    property bool preview: false

    function design(part, name) { win.ask("login.design", [part, name]) }
    function use(part) {
        const says = {
            login: ["Use this login screen?", "It is written into SDDM's folders and shows the next time you sign in."],
            splash: ["Use this start picture?", "The start image is built again with it. That takes a minute or two and cannot be stopped halfway: keep the computer on."],
            menu: ["Use this boot menu?", "The new menu is made beside the old one and checked before it takes its place."]
        }[part];
        win.confirm({ title: says[0], text: says[1] + " You are asked for your password. What was there before is kept in /var/backups/den.", yes: "Use it", no: "Not now", glyph: "\u{F033E}" })
            .then(yes => { if (yes) win.ask("login.apply", part).then(words => { if (words) win.say(words) }) });
    }

    component Bar: Item { // what there is to do about a part
        property string part
        property bool changed
        property string says
        default property alias more: left.data
        width: parent.width; height: Math.max(34, words.height)
        Row {
            id: left
            anchors.verticalCenter: parent.verticalCenter; spacing: 4
        }
        Words {
            id: words
            objectName: parent.part + " says"
            anchors { left: left.right; leftMargin: left.width > 0 ? 14 : 0; right: right.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
            wrapMode: Text.WordWrap; lineHeight: 1.2; font.pixelSize: 11; color: root.busy === parent.part ? Look.accent : Look.dim
            text: root.busy === parent.part ? parent.part === "splash" ? "Waiting for your password, then building the start image. Keep the computer on." : "Waiting for your password…" : parent.says
        }
        Row {
            id: right
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 4
            Press { objectName: parent.parent.part + " back"; visible: parent.parent.changed && !root.busy; words: "As it was"; glyph: "\u{F054C}"; onClicked: root.win.ask("login.back", parent.parent.part) }
            Press { objectName: parent.parent.part + " use"; enabled: parent.parent.changed && !root.busy; words: "Use it"; glyph: "\u{F012C}"; tone: enabled ? "main" : "quiet"; onClicked: root.use(parent.parent.part) }
        }
    }

    // ---- signing in ----
    Card {
        visible: !!root.o
        name: "Login screen"
        a: root.win.part(1)
        Note { visible: !(root.o?.designs.login.length ?? 0); text: "There is no design for SDDM's login screen here."; more: "They are looked for in /usr/share/sddm/themes." }
        Flow {
            id: tiles
            width: parent.width; spacing: 14
            readonly property int across: Math.max(2, Math.floor((width + spacing) / 170))
            Repeater {
                model: root.o?.designs.login.length ?? 0
                LoginTile {
                    required property int index
                    it: root.o?.designs.login[index] ?? ({ id: "", name: "", picture: null })
                    objectName: "login " + it.id
                    width: Math.floor((tiles.width - tiles.spacing * (tiles.across - 1)) / tiles.across)
                    on: root.login.theme === it.id; now: root.login.now === it.id
                    onClicked: if (!on) root.design("login", it.id)
                }
            }
        }
        Fold {
            shown: root.login.options.length > 0
            Item {
                id: known
                readonly property bool wide: width > 720
                // What was there stays while it folds away.
                property var options: []
                property var colors: []
                readonly property var given: root.login
                onGivenChanged: if (given.options.length) { options = given.options; colors = given.colors }
                Component.onCompleted: { options = given.options; colors = given.colors }
                function v(key) { return options.find(o => o.key === key)?.v }
                width: parent.width; height: wide ? Math.max(look.height, lines.height) : look.height + 14 + lines.height
                Column {
                    id: look
                    width: known.wide ? 280 : parent.width; spacing: 12
                    y: known.wide ? 8 : 0
                    LoginSample {
                        objectName: "sample"
                        width: Math.min(parent.width, 340); height: Math.round(width * 9 / 16)
                        colors: known.colors.reduce((all, c) => { all[c.key] = c.color; return all }, {})
                        clock24: known.v("clock24") === true; ambient: known.v("ambient") === true; battery: known.v("showBattery") === true; effects: known.v("effects") ?? "off"
                    }
                    Row {
                        objectName: "swatches"
                        spacing: 5
                        Repeater {
                            model: known.colors.length
                            Rectangle { required property int index; width: 22; height: 14; radius: Look.round(3); color: known.colors[index]?.color ?? "transparent"; border { width: 1; color: Look.fade(Look.fg, 0.25) } Behavior on color { ColorAnimation { duration: Look.slow } } }
                        }
                    }
                    Row {
                        x: -8; spacing: 0
                        Press { objectName: "colors mine"; words: "From my theme"; glyph: "\u{F03D8}"; onClicked: root.win.ask("login.colors", true) }
                        Press { objectName: "colors own"; words: "Its own"; glyph: "\u{F054C}"; onClicked: root.win.ask("login.colors", false) }
                    }
                }
                Column {
                    id: lines
                    x: known.wide ? look.width + 14 : -18; y: known.wide ? 0 : look.height + 14
                    width: parent.width - x + 18
                    Repeater {
                        model: known.options.length
                        Line {
                            required property int index
                            objectName: "option " + (known.options[index]?.key ?? "")
                            s: known.options[index] ?? ({ key: "" }); v: known.options[index]?.v
                            onChosen: value => root.win.ask("login.option", [s.key, value])
                        }
                    }
                }
            }
        }
        Note { visible: root.login.options.length === 0 && root.login.theme !== ""; text: "This design has no options that Den knows." }
        Bar {
            visible: root.login.theme !== ""
            part: "login"; changed: root.login.changed
            Press { objectName: "preview login"; enabled: !root.preview; words: root.preview ? "It is open" : "Preview"; glyph: "\u{F0208}"; onClicked: { root.preview = true; root.win.ask("login.preview").then(() => root.preview = false) } }
        }
    }

    // ---- locking ----
    Sections { id: lock; win: root.win; from: 3 }
    Item {
        width: parent.width; height: 34
        opacity: Look.ramp(0.3, 0.9, root.win.part(4))
        Press { objectName: "preview lock"; anchors.right: parent.right; words: "Preview the lock screen"; glyph: "\u{F0208}"; onClicked: root.win.ask("login.lock") }
    }

    // ---- starting ----
    component Start: Card {
        id: start
        property string part
        property string says
        readonly property var v: root.o?.[part] ?? ({ theme: "", now: "", changed: false })
        readonly property var all: root.o?.designs[part] ?? []
        readonly property string picture: all.find(d => d.id === v.theme)?.picture ?? ""
        default property alias extra: extra.data
        visible: all.length > 0
        Item {
            width: parent.width; height: Math.max(shot.visible ? shot.height : 0, choices.height)
            readonly property bool wide: width > 640
            Thumb { id: shot; visible: start.picture !== "" && parent.wide; width: 192; height: 108; file: start.picture }
            Column {
                id: choices
                x: shot.visible ? shot.width + 18 : 0; width: parent.width - x; spacing: 12
                Pills { objectName: start.part + " designs"; most: parent.width; of: start.all.map(d => [d.id, d.name]); value: start.v.theme; onChosen: one => root.design(start.part, one) }
                Item { id: extra; width: parent.width; height: childrenRect.height }
            }
        }
        Bar { part: start.part; changed: start.v.changed; says: start.says }
    }
    Start { name: "While starting"; part: "splash"; a: root.win.part(6); says: "Goes into the start image, which is built again. That takes a minute or two." }
    Start {
        id: boot
        name: "Boot menu"; part: "menu"; a: root.win.part(8)
        says: "The new menu is made beside the old one and checked before it takes its place."
        Line { x: -18; width: parent.width + 36; objectName: "seconds"; s: ({ key: "seconds", title: "Waits for", help: "", kind: "number", min: 1, max: 30, step: 1, unit: "s" }); v: boot.v.seconds ?? 5; onChosen: value => root.win.latest("seconds", () => root.win.ask("login.option", ["seconds", value])) }
    }
    Words { visible: !!root.o; leftPadding: 18; width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.25; color: Look.dim; font.pixelSize: 11; opacity: Look.ramp(0.3, 0.9, root.win.part(9)); text: "The login screen, the start picture and the boot menu belong to the system, so they ask for your password. What was there before is kept in /var/backups/den." }
}
