import QtQuick
import Rt
import ".."

// How hard the computer works, how bright it shines, and how long that lasts.
Page {
    id: root
    readonly property var o: Rt.state.power ?? ({ known: false, profile: "", profiles: [], light: null, battery: null })
    readonly property var words: ({ "power-saver": "Slow and quiet, and the battery lasts longest", balanced: "Fast when it has to be", performance: "As fast as it can, warmer and louder" })
    Watch { win: root.win; name: "power.watch" }
    Card {
        a: root.win.part(1)
        gap: 18
        Fold {
            shown: !root.o.known
            Note { text: "Looking…"; busy: true }
        }
        Fold {
            shown: root.o.known && root.o.profiles.length > 0
            Act {
                title: "How it runs"
                help: root.words[root.o.profile] ?? ""
                Pills { objectName: "profile"; of: root.o.profiles; value: root.o.profile; onChosen: one => root.win.ask("power.profile", one) }
            }
        }
        Fold {
            shown: root.o.known && root.o.profiles.length === 0
            Note { text: "How it runs cannot be chosen"; more: "The service for it does not answer. It comes with power-profiles-daemon. In a terminal: sudo pacman -Syu power-profiles-daemon" }
        }
        Fold {
            shown: root.o.known && root.o.light !== null
            Act {
                title: "Laptop screen brightness"
                Slide {
                    id: bright
                    objectName: "light"
                    anchors.verticalCenter: parent.verticalCenter
                    width: 230; from: 1; to: 100; step: 1
                    // The keys of the keyboard change it as well.
                    value: there
                    property real there: root.o.light ?? 1
                    Behavior on there { enabled: !bright.held; NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } }
                    Accessible.name: "Laptop screen brightness"
                    onMoved: v => root.win.latest("light", () => root.win.ask("power.light", v))
                }
                Words { mono: true; width: 48; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: Math.round(bright.shown) + "%"; font.pixelSize: 12; color: Look.dim }
            }
        }
    }
    Fold {
        shown: battery.b !== null
        Card {
            id: battery
            readonly property var b: root.o.battery
            // It keeps its words while it leaves.
            property var last: b ?? ({ charge: 0, state: "", low: false, facts: [] })
            onBChanged: if (b) last = b
            name: "Battery"
            a: root.win.part(3)
            Row {
                spacing: 34
                width: parent.width
                Ring {
                    id: ring
                    width: 116
                    property real shown: battery.last.charge
                    Behavior on shown { NumberAnimation { duration: Look.slow * 3; easing.type: Easing.OutCubic } }
                    value: shown / 100 * Look.ramp(0.3, 1, battery.a); danger: battery.last.low
                    Accessible.name: "Battery " + Math.round(battery.last.charge) + "%, " + battery.last.state
                    Column {
                        anchors.centerIn: parent
                        Words { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(ring.shown); color: battery.last.low ? Look.danger : Look.fg; font { pixelSize: 27; weight: Font.Light } }
                        Words { anchors.horizontalCenter: parent.horizontalCenter; text: battery.last.state; color: Look.dim; font.pixelSize: 10 }
                    }
                }
                Flow {
                    width: parent.width - ring.width - parent.spacing
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 30
                    Repeater {
                        model: battery.last.facts.length
                        Column {
                            id: fact
                            required property int index
                            readonly property var f: battery.last.facts[index] ?? ["", ""]
                            objectName: "fact " + f[1]
                            spacing: 4
                            Accessible.role: Accessible.StaticText
                            Accessible.name: f[0] + " " + f[1]
                            Words { text: fact.f[0]; font { pixelSize: 26; weight: Font.Light } }
                            Words { text: fact.f[1]; color: Look.dim; font.pixelSize: 11 }
                        }
                    }
                }
            }
        }
    }
    Card {
        a: root.win.part(5)
        Act {
            help: "When the screens turn off, lock and sleep is set under Login & lock."
            Press { objectName: "to lock"; words: "Go there"; onClicked: root.win.go("Login & lock") }
        }
    }
}
