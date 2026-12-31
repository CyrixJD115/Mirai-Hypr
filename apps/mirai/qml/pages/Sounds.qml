import QtQuick
import Rt
import ".."

// Which sounds there are, how loud, and what each of them is like.
Page {
    id: root
    readonly property var o: Rt.state.sounds ?? ({ groups: {}, on: true, keys: false, building: false })
    rows: [all, keys]
    Words {
        width: parent.width; leftPadding: 18; wrapMode: Text.WordWrap; lineHeight: 1.25; font.pixelSize: 12; color: Look.dim
        opacity: Look.ramp(0.3, 0.8, root.win.part(1))
        text: root.o.on ? "Play a sample beside any group, also while its switch is off." : "Turn on the sounds and raise the volume to hear samples."
    }
    Sections {
        id: all
        win: root.win
        but: ["Key sounds"]
        beside: Row {
            readonly property string key: parent?.s?.key ?? ""
            readonly property var group: root.o.groups[key] ?? null
            Repeater {
                model: parent.group?.all.length ?? 0
                Press {
                    id: play
                    required property int index
                    readonly property var one: parent.group?.all[index] ?? ["", ""]
                    objectName: "play " + one[1]
                    glyph: "\u{F040A}"; words: one[0]
                    enabled: parent.group?.heard ?? false
                    tone: rest.running ? "main" : "quiet"
                    Accessible.name: "Play " + one[0]
                    onClicked: { rest.restart(); root.win.ask("sounds.play", one[1]) }
                    Timer { id: rest; interval: 500 }
                }
            }
        }
    }
    Card {
        a: root.win.part(3 + all.count * 2); pad: 7
        Field {
            x: 18; width: parent.width - 36; height: implicitHeight + 22
            title: "A sound for every key"
            help: root.o.building ? "Building it for your Hyprland. This can take a few minutes…" : "It never keeps which keys you press, and is silent on the lock screen"
            Toggle {
                objectName: "key sounds"
                on: root.o.keys; enabled: !root.o.building; opacity: enabled ? 1 : 0.4
                Accessible.name: "A sound for every key"
                Behavior on opacity { NumberAnimation { duration: Look.quick } }
                onClicked: root.win.ask("sounds.keys", !on)
            }
        }
    }
    Sections { id: keys; win: root.win; only: ["Key sounds"]; from: 4 + all.count * 2 }
}
