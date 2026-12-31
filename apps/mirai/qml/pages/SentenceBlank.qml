import QtQuick
import ".."

// A place in a sentence that is still to be filled in: something to choose, or words.
Tap {
    id: root
    property string text: ""
    property string of: ""              // what stands there while it is empty
    property bool choice: false
    property bool open: false           // its choices are shown
    property bool wide: false           // for many words: takes the whole line, and more of them
    property real most: 400
    readonly property Item input: wide ? many : single
    readonly property bool live: open || input.activeFocus
    signal written(string words)
    signal done()
    implicitHeight: Math.max(34, (choice ? shown.implicitHeight : input.implicitHeight) + 10)
    implicitWidth: wide ? most : Math.min(most, (choice ? shown.implicitWidth + 24 : Math.max(input.implicitWidth, input.text ? 24 : empty.implicitWidth)) + 14)
    Accessible.name: of
    Accessible.role: choice ? Accessible.ComboBox : Accessible.EditableText
    activeFocusOnTab: enabled && choice
    onTextChanged: put()
    Component.onCompleted: put()
    function put() { for (const f of [single, many]) if (!choice && f.text !== text) f.text = text }
    onClicked: if (!choice) input.forceActiveFocus(Qt.MouseFocusReason)
    Rectangle {
        anchors.fill: parent
        radius: Look.round(8)
        color: Look.fade(Look.accent, root.live ? 0.14 : root.hot ? 0.09 : 0.035)
        Behavior on color { ColorAnimation { duration: Look.quick } }
    }
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 1
        color: Look.fade(Look.accent, root.live || root.hot ? 1 : 0.5)
        Behavior on color { ColorAnimation { duration: Look.quick } }
    }
    Written {
        id: shown
        visible: root.choice
        x: 7; anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, root.width - 31)
        elide: Text.ElideRight
        text: root.choice ? root.text || root.of : ""
        color: root.text ? Look.accent : Look.fade(Look.dim, 0.8)
        font.pixelSize: 18
    }
    Glyph {
        visible: root.choice
        anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
        text: "\u{F0140}"; size: 14; color: Look.fade(Look.accent, root.hot || root.open ? 1 : 0.6)
        rotation: root.open ? 180 : 0
        Behavior on rotation { NumberAnimation { duration: Look.quick } }
    }
    TextInput {
        id: single
        visible: !root.choice && !root.wide
        x: 7; anchors.verticalCenter: parent.verticalCenter
        width: root.width - 14
        clip: contentWidth > width
        activeFocusOnTab: !root.choice && !root.wide
        color: Look.accent
        selectionColor: Look.fade(Look.accent, 0.35); selectedTextColor: Look.fg
        selectByMouse: true
        maximumLength: 2000
        font { family: Look.font; pixelSize: 18 }
        onTextEdited: root.written(text)
        onAccepted: root.done()
    }
    TextEdit {
        id: many
        visible: !root.choice && root.wide
        x: 7; anchors.verticalCenter: parent.verticalCenter
        width: root.width - 14
        activeFocusOnTab: !root.choice && root.wide
        wrapMode: TextEdit.Wrap
        textFormat: TextEdit.PlainText
        color: Look.accent
        selectionColor: Look.fade(Look.accent, 0.35); selectedTextColor: Look.fg
        selectByMouse: true
        font { family: Look.font; pixelSize: 18 }
        onTextChanged: if (text !== root.text) root.written(text)
        // Enter is "go"; with Shift it is a new line.
        Keys.onReturnPressed: event => { if (event.modifiers & Qt.ShiftModifier) event.accepted = false; else root.done() }
        Keys.onEnterPressed: root.done()
        Keys.onTabPressed: nextItemInFocusChain(true)?.forceActiveFocus(Qt.TabFocusReason)
        Keys.onBacktabPressed: nextItemInFocusChain(false)?.forceActiveFocus(Qt.BacktabFocusReason)
    }
    Words {
        id: empty
        visible: !root.choice && !input.text
        x: 7; anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, root.width - 14)
        elide: Text.ElideRight
        text: root.of; color: Look.fade(Look.dim, 0.6); font.pixelSize: 18
    }
}
