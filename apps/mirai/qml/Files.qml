import QtQuick
import Rt

// Fyzen Explorer itself: whether it is there, which one, and the way to it.
Card {
    id: root
    property var win
    property var there: undefined       // what it calls itself; null when it is missing
    /// Without room the signs have to say it.
    readonly property bool tight: width < 600
    a: win.part(1); pad: 7
    function look() { Rt.call("fyzen.look").then(v => there = v ?? null) }
    function open(settings) { win.ask("fyzen.open", settings).then(look) }
    Component.onCompleted: look()
    Connections { target: root.win; function onActiveChanged() { if (root.win.active) root.look() } }
    Field {
        objectName: "fyzen"
        x: 18; width: parent.width - 36; height: implicitHeight + 22
        title: root.there === undefined ? "Looking for Fyzen Explorer…" : root.there === null ? "Fyzen Explorer is not installed" : root.there
        help: root.there === undefined ? "" : root.there === null ? "You can choose here how it begins, before you install it." : "Its own settings come first. Choose “Follow Den” there to use these."
        Press { objectName: "fyzen settings"; glyph: "\u{F0493}"; words: root.tight ? "" : "Its settings"; hint: root.tight ? "Its settings" : ""; enabled: !!root.there; onClicked: root.open(true) }
        Press { objectName: "fyzen open"; glyph: "\u{F024B}"; words: root.tight ? "" : "Open"; hint: root.tight ? "Open it" : ""; enabled: !!root.there; tone: "main"; onClicked: root.open(false) }
    }
}
