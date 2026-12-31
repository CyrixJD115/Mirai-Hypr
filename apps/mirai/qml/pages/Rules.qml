import QtQuick
import Rt
import ".."

// What single programs do: float, open somewhere, look different.
Page {
    id: root
    readonly property var o: Rt.state.apps ?? ({ seen: false, open: 0, free: [], all: 0 })
    property var open: []               // cards that are unfolded
    function find(key) { for (let i = 0; i < cards.count; i++) if (cards.itemAtIndex(i)?.app === key) return cards.itemAtIndex(i); return null }
    function look() { Rt.call("rules.windows").catch(() => {}) }
    Component.onCompleted: look()
    Connections { target: root.win; function onActiveChanged() { if (root.win.active) root.look() } }
    function add(app) {
        win.ask("rules.edit", { do: "add", app: app }).then(key => { if (key === null) return; typed.input.text = ""; open = [...open, key]; win.say(`A rule for ${app.trim()}: it floats, for now.`, false, true) });
    }
    /// The last part of a class says enough: org.kde.dolphin.
    function short(app) { const all = app.split("."); return all.length > 2 ? all[all.length - 1] : app }

    Card {
        a: root.win.part(1)
        name: "For a program that is open"
        Flow {
            visible: root.o.free.length > 0
            width: parent.width; spacing: 4
            Repeater {
                model: root.o.free.length
                Press {
                    required property int index
                    readonly property string app: root.o.free[index] ?? ""
                    objectName: "for " + app
                    glyph: "\u{F0415}"; words: root.short(app); hint: app
                    onClicked: root.add(app)
                }
            }
        }
        Note { visible: !root.o.free.length; busy: !root.o.seen; text: !root.o.seen ? "Looking for open windows…" : root.o.open ? "Every program that is open has a rule." : "No window is open, or Hyprland does not answer." }
        Row {
            width: parent.width; spacing: 8
            Entry { id: typed; objectName: "class"; width: Math.min(320, parent.width - 110); live: true; hint: "or type its class…"; input.onAccepted: if (input.text.trim()) root.add(input.text) }
            Press { objectName: "add"; glyph: "\u{F0415}"; words: "Add"; enabled: typed.input.text.trim() !== ""; tone: enabled ? "main" : "quiet"; onClicked: root.add(typed.input.text) }
        }
    }
    Words { visible: root.o.all > 0; leftPadding: 18; width: parent.width; wrapMode: Text.WordWrap; text: "They count for windows that open from now on."; color: Look.dim; font.pixelSize: 12; opacity: Look.ramp(0.3, 0.8, root.win.part(2)) }
    Note { visible: root.o.all === 0; leftPadding: 18; text: "No rules yet"; more: "A rule can let a program float, open it on a workspace, or make it look different from the others."; opacity: Look.ramp(0.3, 0.8, root.win.part(2)) }
    ListView {
        id: cards
        width: parent.width; height: contentHeight
        interactive: false
        spacing: 12
        model: Rt.lists.rules
        component Go: NumberAnimation { property: "y"; duration: Look.slow; easing.type: Easing.OutCubic }
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Look.slow } }
        remove: Transition { NumberAnimation { property: "opacity"; to: 0; duration: Look.quick } }
        displaced: Transition { Go {} NumberAnimation { property: "opacity"; to: 1; duration: Look.quick } }
        delegate: RuleCard {
            required property int index
            width: cards.width
            win: root.win
            a: root.win.part(2 + index)
            open: root.open.includes(key)
            onToggled: root.open = open ? root.open.filter(k => k !== key) : [...root.open, key]
        }
    }
}
