import QtQuick
import Rt
import ".."

// A shortcut that is being made: what it does, what it is called, its keys.
Column {
    id: root
    property var win
    property string kind: "run"         // run, go, take, or a group of ready-made ones
    property var act: null
    property var got: null
    property var said: ({ missing: "", name: "" })
    readonly property var groups: Rt.state.ready ?? []
    readonly property bool words: ["run", "go", "take"].includes(kind)
    readonly property var draft: ({ what: words ? kind : "ready", words: words ? param.input.text : "", act: words ? null : act, name: name.input.text, keys: got?.keys ?? "" })
    signal made(string key)
    signal gone()
    spacing: 14
    onDraftChanged: Qt.callLater(look)
    Component.onCompleted: look()
    function look() { Rt.call("keys.look", draft).then(r => said = r) }
    function begin() { param.input.forceActiveFocus(Qt.OtherFocusReason) }
    function pick(k) { kind = k; act = null; param.input.text = "" }
    function add() {
        if (said.missing) return;
        win.ask("keys.add", draft).then(key => { if (key) { win.say(`“${said.name}” is there.`, false, true); clear(); made(key) } });
    }
    function clear() { param.input.text = ""; name.input.text = ""; act = null; got = null; ear.stop() }

    Pills {
        width: parent.width; most: width
        of: [["run", "Run"], ...root.groups.map(g => [g.name, g.name]), ["go", "Go to"], ["take", "Take to"]]
        value: root.kind
        onChosen: k => root.pick(k)
    }
    Item { // each kind makes room for what it asks
        width: parent.width; height: one.height + many.height
        Fold {
            id: one
            shown: root.words
            Field {
                title: root.kind === "run" ? "Command" : "Workspace"
                help: root.kind === "take" ? "The window goes along" : ""
                height: 40
                Entry { id: param; objectName: "param"; live: true; width: Math.min(460, root.width - 150); hint: root.kind === "run" ? "firefox, or kitty btop" : "a number"; input.onAccepted: root.add() }
            }
        }
        Column {
            id: many
            y: one.height; width: parent.width
            Repeater {
                model: root.groups.length
                Fold {
                    id: group
                    required property int index
                    readonly property var g: root.groups[index] ?? { name: "", all: [] }
                    shown: root.kind === g.name
                    Flow {
                        width: root.width; spacing: 4
                        Repeater {
                            model: group.g.all.length
                            Press {
                                required property int index
                                readonly property var one: group.g.all[index] ?? { name: "", act: null }
                                objectName: "act " + one.name
                                words: one.name
                                tone: root.act && JSON.stringify(root.act) === JSON.stringify(one.act) ? "main" : "quiet"
                                onClicked: root.act = one.act
                            }
                        }
                    }
                }
            }
        }
    }
    Field {
        title: "Name"
        height: 32
        Entry { id: name; objectName: "name"; live: true; width: Math.min(460, root.width - 150); hint: root.said.name || "optional"; input.maximumLength: 40; input.onAccepted: root.add() }
    }
    Field {
        title: "Keys"
        help: root.got?.owner ? `${root.got.owner} has these keys now. It will lose them.` : ""
        height: Math.max(32, implicitHeight)
        Keycaps { visible: !!root.got; anchors.verticalCenter: parent.verticalCenter; caps: root.got?.caps ?? []; lit: true; tone: root.got?.owner ? Look.danger : Look.accent }
        Item { visible: !!root.got; width: 6; height: 1 }
        Press { objectName: "record"; anchors.verticalCenter: parent.verticalCenter; words: root.got ? "Other keys" : "Record keys"; glyph: "\u{F030C}"; tone: root.got ? "quiet" : "main"; enabled: !ear.listening; onClicked: ear.begin() }
    }
    Fold {
        shown: ear.listening
        Recorder { id: ear; width: parent.width; win: root.win; ending: false; onHeard: g => { root.got = g; phase = ""; name.input.forceActiveFocus(Qt.OtherFocusReason) } }
    }
    Item {
        width: parent.width; height: 32
        Words { objectName: "missing"; anchors.verticalCenter: parent.verticalCenter; width: parent.width - ends.width - 16; elide: Text.ElideRight; text: root.said.missing; color: Look.dim; font.pixelSize: 12 }
        Row {
            id: ends
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 4
            Press { objectName: "cancel new"; words: "Cancel"; onClicked: { root.clear(); root.gone() } }
            Press { objectName: "add"; words: "Add"; glyph: "\u{F0415}"; tone: "main"; enabled: !root.said.missing; onClicked: root.add() }
        }
    }
}
