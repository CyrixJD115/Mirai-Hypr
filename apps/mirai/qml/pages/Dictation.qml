import QtQuick
import Rt
import ".."

// Speak, and it is written: when Voxtype listens, and how well.
Page {
    id: root
    readonly property var o: Rt.state.voice ?? ({ known: false, here: false, on: false, ready: false, language: "", english: true, models: [], keys: "", free: "", busy: "", part: null })
    Component.onCompleted: Rt.call("dictation.look").catch(() => {})
    readonly property bool free: o.busy === ""
    readonly property bool there: o.known && o.here

    Fold {
        shown: !root.o.known
        Card { a: root.win.part(1); Note { text: "Looking…"; busy: true } }
    }
    Fold {
        shown: root.o.known && !root.o.here
        Card {
            a: root.win.part(1)
            Missing { win: root.win; program: "Voxtype"; command: "yay -S voxtype-bin"; help: "It listens when you ask it to and types what you say, all on this computer. It comes from the AUR." }
        }
    }
    Fold {
        shown: root.there
        Card {
            a: root.win.part(1)
            gap: 18
            Act {
                title: "Listen when I ask"
                help: root.o.ready ? "Press the shortcut, speak, press it again: the words are typed where the cursor is" : "Choose a model below first"
                Toggle { objectName: "listen"; on: root.o.on; enabled: root.free && (root.o.ready || root.o.on); Accessible.name: "Listen when I ask"; onClicked: root.win.ask("dictation.on", !on) }
            }
            Act {
                title: "Dictate"
                help: root.o.keys ? "Change it under Shortcuts" : "It has no shortcut yet. " + root.o.free + " is free to use or change."
                Press { objectName: "keys"; visible: root.o.keys !== ""; words: root.o.keys; hint: "To the shortcuts"; onClicked: root.win.go("Shortcuts") }
                Press { objectName: "add keys"; visible: root.o.keys === ""; words: "Add it"; glyph: "\u{F0415}"; tone: "main"; onClicked: root.win.ask("dictation.keys") }
            }
            Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.25; color: Look.dim; font.pixelSize: 11; text: "Everything is worked out on this computer. Nothing you say is sent anywhere." }
        }
    }
    Fold {
        shown: root.there
        Card {
            name: "How well it listens"
            a: root.win.part(3)
            gap: 14
            Repeater {
                model: root.o.models.length
                Column {
                    id: model
                    required property int index
                    readonly property var m: root.o.models[index] ?? ({ name: "", words: "", size: "", here: false, mine: false })
                    readonly property bool busy: root.o.busy === m.name
                    readonly property bool comes: busy && !m.here
                    objectName: "model " + m.name
                    width: parent.width
                    Act {
                        title: model.m.name
                        tone: model.m.mine ? Look.accent : Look.fg
                        help: model.m.words
                        Words { objectName: "part"; mono: true; visible: model.comes; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 12; text: root.o.part === null ? "…" : Math.round(root.o.part * 100) + "% of " + model.m.size; color: Look.dim }
                        Press { objectName: "stop"; visible: model.comes; words: "Stop"; onClicked: root.win.ask("dictation.stop") }
                        Press {
                            objectName: "take"
                            visible: !model.comes
                            enabled: root.free || model.m.mine
                            words: model.m.mine ? "In use" : model.busy ? "Working…" : model.m.here ? "Use it" : "Get, " + model.m.size
                            glyph: model.m.mine || model.m.here || model.busy ? "" : "\u{F01DA}"
                            tone: model.m.mine ? "main" : "quiet"
                            Accessible.name: words + ": " + model.m.name
                            onClicked: if (!model.m.mine) root.win.ask("dictation.model", model.m.name).then(used => { if (used) root.win.say(model.m.name + " listens now.") })
                        }
                    }
                    Fold { // how much of it is here already
                        shown: model.comes
                        Item {
                            width: model.width; height: 14
                            Rectangle { y: 9; width: parent.width; height: 3; radius: 1.5; color: Look.fade(Look.line, 0.5) }
                            Rectangle { y: 9; height: 3; radius: 1.5; color: Look.accent; width: parent.width * (root.o.part ?? 0); Behavior on width { NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } } }
                        }
                    }
                }
            }
        }
    }
    Fold {
        shown: root.there && !root.o.english
        Card {
            a: root.win.part(5)
            Act {
                title: "Language"
                Pills { objectName: "language"; of: [["en", "English"], ["auto", "Whatever I speak"]]; value: root.o.language; enabled: root.free; onChosen: one => root.win.ask("dictation.language", one) }
            }
        }
    }
}
