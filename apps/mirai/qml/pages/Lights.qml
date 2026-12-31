import QtQuick
import Rt
import ".."

// What in this computer can glow, and when it does.
Page {
    id: root
    rows: [settings]
    readonly property var o: Rt.state.lights ?? ({ here: true, known: false, found: [], busy: "" })
    Fold {
        shown: !root.o.here
        Card {
            a: root.win.part(1)
            Missing { win: root.win; program: "OpenRGB"; command: "sudo pacman -Syu openrgb"; help: "It speaks to the lights of keyboards, mice, fans and boards of many makers." }
        }
    }
    Sections { id: settings; win: root.win; from: 1; visible: root.o.here && count > 0 }
    Fold {
        shown: root.o.here
        Card {
            name: "What glows"
            a: root.win.part(3)
            Deed {
                title: "Devices"
                help: root.o.busy === "look" ? "Looking at your hardware…"
                    : !root.o.known ? "OpenRGB looks at every device in the computer, which takes some seconds"
                    : root.o.found.length === 0 ? "Nothing here can glow, or OpenRGB may not reach it (its udev rules are missing)"
                    : root.o.found.length === 1 ? "One can glow" : root.o.found.length + " can glow"
                Waiting { words: root.o.busy === "glow" ? "Lighting up…" : "Looking…"; on: root.o.busy !== ""; onStopped: root.win.ask("lights.stop") }
                Press { objectName: "look"; visible: root.o.busy === ""; words: "Look for lights"; glyph: "\u{F0349}"; onClicked: root.win.ask("lights.look") }
                Press { objectName: "glow"; visible: root.o.busy === ""; enabled: root.o.found.length > 0; words: "Glow now"; tone: "main"; onClicked: root.win.ask("lights.glow") }
            }
            Repeater {
                model: root.o.found.length
                Fold {
                    id: one
                    required property int index
                    property bool here: false
                    Component.onCompleted: here = true
                    shown: here
                    Row {
                        spacing: 12
                        // In the colour that they are given.
                        Rectangle { width: 9; height: 9; radius: Look.round(5); anchors.verticalCenter: parent.verticalCenter; color: Look.accent; Rectangle { anchors { fill: parent; margins: -4 } z: -1; radius: Look.round(9); color: Look.fade(Look.accent, 0.2) } }
                        Words { objectName: "light"; width: Math.min(implicitWidth, one.width - 21); elide: Text.ElideRight; text: root.o.found[one.index] ?? "" }
                    }
                }
            }
        }
    }
}
