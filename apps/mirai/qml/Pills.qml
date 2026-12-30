import QtQuick

// One of several. They wrap when there are many.
Flow {
    id: root
    property var of: []             // [value, name]
    property var value
    property real most: 400
    /// The font is as wide everywhere, so this is known before anything is laid out.
    readonly property real needed: of.reduce((sum, o) => sum + 38 + Math.ceil(o[1].length * 8.02), -3)
    signal chosen(var value)
    readonly property string now: JSON.stringify(value) ?? ""
    spacing: 4
    width: Math.min(most, needed)
    Repeater {
        model: root.of.length
        Press {
            required property int index
            readonly property var one: root.of[index] ?? ["", ""]
            readonly property bool on: JSON.stringify(one[0]) === root.now
            words: one[1]
            tone: on ? "main" : "quiet"
            implicitHeight: 30
            onClicked: if (!on) root.chosen(one[0])
        }
    }
}
