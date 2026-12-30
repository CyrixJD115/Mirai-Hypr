import QtQuick
import qs.core
import qs.panel
import qs.parts as Mirai

// What a part from somebody else wants to run, and whether it may.
Column {
    id: root
    required property var part
    property bool brief: false // in the editor
    signal done()
    readonly property var commands: Own.commands(part?.set)
    width: 330
    spacing: 8
    Mirai.Label { width: parent.width; wrapMode: Text.Wrap; track: 0.2; color: Theme.amber; font.pixelSize: 12; text: root.commands.length === 1 ? "This part wants to run a command" : `This part wants to run ${root.commands.length} commands` }
    Mirai.Label { width: parent.width; wrapMode: Text.WrapAnywhere; maximumLineCount: 2; track: 0; text: root.part?.set.from === "pasted" ? "It was pasted" : "From " + (root.part?.set.from ?? "") }
    Repeater {
        model: root.commands
        Rectangle {
            required property string modelData
            width: root.width; height: said.implicitHeight + 10
            color: Qt.alpha(Theme.amber, 0.07)
            Rectangle { width: 2; height: parent.height; color: Theme.amber }
            Text { id: said; x: 10; y: 5; width: parent.width - 16; text: parent.modelData; textFormat: Text.PlainText; wrapMode: Text.WrapAnywhere; color: Theme.fg; font { family: "monospace"; pixelSize: 11 } }
        }
    }
    Row {
        spacing: 6
        Mirai.TextButton { objectName: "allow"; height: 32; on: true; text: "Allow"; onClicked: { Panels.setPart(root.part.id, "allowed", true); root.done() } }
        Mirai.TextButton { visible: !root.brief; height: 32; text: "Not now"; onClicked: root.done() }
    }
}
