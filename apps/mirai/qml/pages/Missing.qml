import QtQuick
import Rt
import ".."

// A program that this page needs and that is not here: what it is for, and how
// to get it.
Column {
    id: root
    property var win
    property string program: ""
    property string help: ""
    property string command: ""
    width: parent?.width ?? 0
    spacing: 14
    Deed {
        title: root.program + " is not installed"
        help: root.help
        Press { objectName: "again"; words: "Look again"; glyph: "\u{F0450}"; onClicked: root.win.ask("go", Rt.state.page.name) }
    }
    Tap {
        id: copy
        objectName: "copy command"
        width: Math.min(parent.width, line.implicitWidth + 64); implicitHeight: 34
        Accessible.name: "Copy: " + root.command
        onClicked: { Rt.copy(root.command); root.win.say("Copied. Paste it into a terminal.") }
        Rectangle { anchors.fill: parent; radius: Look.round(8); color: Look.fade(Look.accent, copy.hot ? 0.08 : 0.03); border { width: 1; color: Look.fade(copy.hot ? Look.accent : Look.line, copy.hot ? 0.6 : 0.5) } Behavior on color { ColorAnimation { duration: Look.quick } } }
        Words { id: line; mono: true; x: 14; width: parent.width - 54; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: root.command }
        Glyph { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } text: "\u{F018F}"; size: 15; color: copy.hot ? Look.accent : Look.dim }
    }
}
