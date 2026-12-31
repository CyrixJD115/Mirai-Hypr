import QtQuick
import Rt
import "../den"

// The picture is there. What shall become of it?
FocusScope {
    id: root
    property var win
    property Studio studio
    readonly property var sheet: Rt.state.sheet ?? ({ w: 1, h: 1 })
    property real a: 0
    property bool busy: false
    focus: true
    Component.onCompleted: { win.width = 720; win.height = 520; a = 1; copy.forceActiveFocus(Qt.TabFocusReason) }
    Behavior on a { NumberAnimation { duration: Look.opening } }
    function out(to) { if (busy) return; busy = true; win.ask("out", { to: to }).then(r => { busy = false; if (r) win.leave() }) }
    Backdrop { anchors.fill: parent; pulse: Pulse { wanted: false } goal: Qt.vector4d(root.width - 60, 56, 22, 0.8); Component.onCompleted: enter() }
    DragHandler { target: null; onActiveChanged: if (active) root.Window.window.startSystemMove() }
    Keys.onEscapePressed: win.leave()
    Keys.onPressed: event => {
        const ctrl = event.modifiers & Qt.ControlModifier;
        if (ctrl && event.key === Qt.Key_C) out("copy"); else if (ctrl && event.key === Qt.Key_S) out("save"); else if (event.key === Qt.Key_E) Rt.call("reopen"); else return;
        event.accepted = true;
    }
    Column {
        anchors { fill: parent; margins: 28 }
        spacing: 18
        Column {
            spacing: 5
            Small { text: "Your picture"; px: 24; font.weight: Font.Light }
            Small { mono: true; color: Look.dim; text: root.sheet.w + " × " + root.sheet.h }
        }
        Frame {
            a: root.a
            width: parent.width; height: root.height - 210
            Image { anchors { fill: parent; margins: 14 } source: root.sheet.file ? "file://" + root.sheet.file : ""; fillMode: Image.PreserveAspectFit; asynchronous: true; mipmap: true }
        }
        Row {
            anchors.right: parent.right
            spacing: 6
            Press { objectName: "drop"; glyph: "\u{F0A7A}"; words: "Throw away"; onClicked: root.win.leave() }
            Press { objectName: "edit"; glyph: "\u{F11E4}"; words: "Edit"; onClicked: Rt.call("reopen") }
            Press { objectName: "save"; glyph: "\u{F0818}"; words: "Save"; onClicked: root.out("save") }
            Press { id: copy; objectName: "copy"; glyph: "\u{F018F}"; words: "Copy"; tone: "main"; onClicked: root.out("copy") }
        }
    }
}
