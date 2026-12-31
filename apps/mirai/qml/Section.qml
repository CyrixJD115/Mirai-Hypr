import QtQuick
import Rt

// The settings of one section, with the rare ones folded away.
Column {
    id: root
    property var section: ({ name: "", rows: [] })
    property real a: 1
    property var win
    property bool open: false
    property bool small: false
    property Component beside: null
    function find(key) { for (let i = 0; i < lines.count; i++) if (lines.itemAt(i)?.key === key) return lines.itemAt(i); return null }
    width: parent?.width ?? 0
    spacing: 9
    Words { visible: root.section.name; leftPadding: 18; caps: true; text: root.section.name; color: Look.second; opacity: Look.ramp(0.3, 0.8, root.a) }
    Frame {
        a: root.a
        width: parent.width; height: inside.height + 14
        Column {
            id: inside
            x: 7; y: 7; width: parent.width - 14
            Repeater {
                id: lines
                model: root.section.rows.length
                Fold {
                    id: fold
                    required property int index
                    readonly property var s: root.section.rows[index] ?? ({ key: "" })
                    readonly property string key: s.key
                    readonly property var now: Rt.state.values?.[key] ?? null
                    readonly property alias line: line
                    shown: !s.deep || root.open
                    Line {
                        id: line
                        s: fold.s; v: fold.now?.v; changed: fold.now?.set ?? false; small: root.small; beside: root.beside
                        onChosen: value => root.win.set(fold.key, value)
                        onReset: root.win.ask("reset", fold.key)
                        onElsewhere: root.win.old(Rt.state.page.name)
                    }
                }
            }
            Press { visible: (root.section.deep ?? 0) > 0; glyph: root.open ? "\u{F0143}" : "\u{F0140}"; words: root.open ? "Less" : root.section.deep + " more"; onClicked: root.open = !root.open }
        }
    }
}
