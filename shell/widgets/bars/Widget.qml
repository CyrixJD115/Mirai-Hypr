import QtQuick
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    reads: true
    implicitWidth: opt("width"); implicitHeight: opt("height") + 40
    readonly property bool cores: opt("what") === "cores"
    readonly property var all: cores ? (Readings.r.cores ?? []).map((v, i) => ({ v, name: String(i + 1), words: Math.round(v * 100) }))
        : [1, 2, 3, 4, 5, 6].map(i => opt("bar" + i)).map(k => ({ key: k, v: Readings.level(k), name: Readings.short_[k] ?? k.toUpperCase().slice(0, 5), words: Readings.show(k) }))
    Repeater {
        model: root.all.length
        Item {
            id: one
            required property int index
            readonly property var d: root.all[index] ?? ({ v: 0, name: "", words: "" })
            x: index * root.width / root.all.length; width: root.width / root.all.length; height: root.height
            Repeater { // cells that light up from below
                model: Math.floor(root.opt("height") / 4)
                Rectangle {
                    required property int index
                    readonly property real at: index / Math.floor(root.opt("height") / 4)
                    x: 3; width: one.width - 6; height: 2; y: 18 + root.opt("height") - (index + 1) * 4
                    color: one.d.v > 0.93 ? Theme.rose : Theme.heat(root.tone, at, one.d.key)
                    opacity: at < one.d.v ? 0.45 + 0.55 * at / Math.max(0.05, one.d.v) : 0.09
                    Behavior on opacity { NumberAnimation { duration: 300 } }
                }
            }
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: one.d.words; font.pixelSize: one.width < 34 ? 9 : 11; track: 0; color: Theme.fg }
            Label { anchors.bottom: parent.bottom; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: one.d.name; font.pixelSize: 9; track: 1; color: root.tone }
        }
    }
}
