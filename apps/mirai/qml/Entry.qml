import QtQuick

// Text that counts once it is confirmed.
Item {
    id: root
    property string value: ""
    property string hint: ""
    property int size: 13
    property bool live: false           // no button: every letter counts
    readonly property bool changed: input.text !== value
    property alias input: input
    signal done(string words)
    implicitHeight: 32
    onValueChanged: if (!input.activeFocus && !live) input.text = value
    Component.onCompleted: input.text = value
    function commit() { if (changed) done(input.text) }
    Rectangle {
        id: box
        anchors { fill: parent; rightMargin: root.live ? 0 : 40 }
        radius: Look.round(8)
        color: Look.fade(Look.accent, input.activeFocus ? 0.05 : 0.02)
        border { width: 1; color: Look.fade(input.activeFocus ? Look.accent : Look.line, input.activeFocus ? 0.45 : 0.4) }
        Behavior on color { ColorAnimation { duration: Look.quick } }
        Behavior on border.color { ColorAnimation { duration: Look.quick } }
        clip: true
        TextInput {
            id: input
            anchors { left: parent.left; right: parent.right; leftMargin: 11; rightMargin: 11; verticalCenter: parent.verticalCenter }
            color: Look.fg
            selectionColor: Look.fade(Look.accent, 0.35); selectedTextColor: Look.fg
            selectByMouse: true
            activeFocusOnTab: true
            font { family: Look.font; pixelSize: Look.sized(root.size, Look.font); features: Look.features(Look.font) }
            onAccepted: root.commit()
            Keys.onEscapePressed: event => { if (root.live || !root.changed) event.accepted = false; else text = root.value }
        }
        Words { visible: !input.text; anchors { left: parent.left; leftMargin: 11; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; text: root.hint; color: Look.fade(Look.dim, 0.6); size: root.size }
    }
    Press { visible: !root.live; anchors { right: parent.right; verticalCenter: parent.verticalCenter } glyph: "\u{F012C}"; hint: "Use it"; enabled: root.changed; tone: root.changed ? "main" : "quiet"; onClicked: root.commit() }
}
