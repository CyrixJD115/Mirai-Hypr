import QtQuick
import Rt
import "../den"

// The words of what was just chosen, in a small window of their own.
FocusScope {
    id: root
    property var win
    property Studio studio
    readonly property var o: Rt.state.words ?? ({ busy: true })
    property real a: 0
    Component.onCompleted: { win.width = 720; win.height = 520; a = 1; forceActiveFocus() }
    Behavior on a { NumberAnimation { duration: Look.opening } }
    focus: true
    Keys.onEscapePressed: win.close()
    Backdrop { anchors.fill: parent; pulse: Pulse { wanted: false } goal: Qt.vector4d(root.width - 60, root.height - 56, 24, 0.7); Component.onCompleted: enter() }
    DragHandler { target: null; onActiveChanged: if (active) root.Window.window.startSystemMove() }
    Flickable {
        anchors { fill: parent; margins: 26; topMargin: 20 }
        contentHeight: all.height; clip: true; boundsBehavior: Flickable.StopAtBounds
        Column {
            id: all
            width: parent.width; spacing: 18
            Row {
                spacing: 14
                Frame {
                    a: root.a; small: true
                    width: 120; height: 68
                    Image { anchors { fill: parent; margins: 5 } source: root.o.file ? "file://" + root.o.file : ""; fillMode: Image.PreserveAspectFit; asynchronous: true; mipmap: true }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter; spacing: 5
                    Small { text: "In this picture"; px: 22; font.weight: Font.Light }
                    Small { mono: true; color: Look.dim; text: (root.o.w ?? 0) + " × " + (root.o.h ?? 0) }
                }
            }
            Wording { win: root.win; found: root.o.found ?? null; busy: root.o.busy ?? false; most: Math.max(140, root.height - 330) }
        }
    }
    Row {
        anchors { right: parent.right; top: parent.top; margins: 10 }
        Key { objectName: "to edit"; glyph: "\u{F11E4}"; words: "Mark the picture"; onClicked: Rt.call("reopen") }
        Key { objectName: "close"; glyph: "\u{F0156}"; words: "Close"; key: "Esc"; onClicked: root.win.close() }
    }
}
