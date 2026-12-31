import QtQuick

// A number to type instead of finding it with the slider. It counts once it is
// confirmed; Escape and leaving it bring back what was there.
Row {
    id: root
    property real value: 0
    property string unit: ""
    property string title: ""
    signal done(real value)
    readonly property bool changed: input.activeFocus && input.text !== String(value) && input.text !== ""
    spacing: 8
    function commit() { const n = Number(input.text); if (changed && !isNaN(n)) done(n); input.focus = false }
    onValueChanged: if (!input.activeFocus) input.text = String(value)
    Component.onCompleted: input.text = String(value)
    Rectangle {
        width: 50; height: 28; radius: Look.round(8)
        color: Look.fade(Look.accent, input.activeFocus ? 0.05 : 0.02)
        border { width: 1; color: Look.fade(input.activeFocus ? Look.accent : Look.line, input.activeFocus ? 0.45 : 0.4) }
        Behavior on border.color { ColorAnimation { duration: Look.quick } }
        TextInput {
            id: input
            objectName: "typed " + root.title
            anchors { left: parent.left; right: parent.right; margins: 8; verticalCenter: parent.verticalCenter }
            horizontalAlignment: Text.AlignRight
            color: Look.fg; selectionColor: Look.fade(Look.accent, 0.35); selectedTextColor: Look.fg
            font { family: Look.mono; pixelSize: 13 }
            clip: true; selectByMouse: true; activeFocusOnTab: true; maximumLength: 5
            inputMethodHints: Qt.ImhDigitsOnly
            validator: IntValidator { bottom: 0 }
            Accessible.name: root.title
            onActiveFocusChanged: if (activeFocus) selectAll(); else text = String(root.value)
            Keys.onReturnPressed: root.commit()
            Keys.onEnterPressed: root.commit()
            Keys.onEscapePressed: { text = String(root.value); focus = false }
        }
    }
    Item { // what it counts in, or the way to confirm it
        width: 28; height: 28
        Words { anchors.verticalCenter: parent.verticalCenter; text: root.unit; color: Look.dim; font.pixelSize: 12; opacity: root.changed ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Look.quick } } }
        Press { anchors.centerIn: parent; glyph: "\u{F012C}"; tone: "main"; hint: "Use it"; activeFocusOnTab: false; opacity: root.changed ? 1 : 0; visible: opacity > 0; enabled: root.changed; Behavior on opacity { NumberAnimation { duration: Look.quick } } onClicked: root.commit() }
    }
}
