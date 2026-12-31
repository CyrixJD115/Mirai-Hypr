import QtQuick
import Rt
import ".."

// What goes on while something is built, tried or fetched, as the programs tell it.
// It stays when it did not work, with the reason.
Fold {
    id: root
    property var win
    /// Whose work this is.
    property string of: ""
    readonly property var o: Rt.state.pluginWork ?? null
    readonly property bool mine: !!o && o.name === of && o.what !== "" && (!o.over || o.bad !== "")
    property bool away: false
    // What it said stays to be read while it folds away.
    property var seen: ({ what: "", lines: [], share: null, since: 0, over: false, bad: "" })
    onOChanged: if (mine) { seen = o; if (!o.over) away = false }
    onMineChanged: if (mine) seen = o
    Component.onCompleted: if (mine) seen = o
    shown: mine && !away
    property real now: Date.now()
    Timer { interval: 1000; repeat: true; triggeredOnStart: true; running: root.shown && !root.seen.over && root.win.active; onTriggered: root.now = Date.now() }
    readonly property int seconds: Math.max(0, Math.floor((now - seen.since) / 1000))
    Item {
        width: parent.width
        height: inside.height + 42
        Rectangle { y: 6; width: parent.width; height: parent.height - 14; radius: Look.round(10); color: Look.fade(Look.ink, 0.55); border { width: 1; color: Look.fade(root.seen.over ? Look.danger : Look.accent, 0.3) } }
        Column {
            id: inside
            x: 14; y: 16; width: parent.width - 28; spacing: 9
            Item {
                width: parent.width; height: 28
                Written { objectName: "work what"; anchors.verticalCenter: parent.verticalCenter; width: parent.width - side.width - 12; elide: Text.ElideRight; text: root.seen.over ? "It did not work" : root.seen.what; color: root.seen.over ? Look.danger : Look.accent }
                Row {
                    id: side
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 12
                    Words { visible: !root.seen.over && root.seen.share !== null; mono: true; anchors.verticalCenter: parent.verticalCenter; text: Math.round((root.seen.share ?? 0) * 100) + " %"; color: Look.fg }
                    Words { visible: !root.seen.over; mono: true; anchors.verticalCenter: parent.verticalCenter; text: Math.floor(root.seconds / 60) + ":" + String(root.seconds % 60).padStart(2, "0"); color: Look.dim }
                    Press { objectName: "stop work"; visible: !root.seen.over; words: "Stop"; glyph: "\u{F04DB}"; tone: "danger"; onClicked: root.win.ask("plugins.stop") }
                    Press { objectName: "copy work"; visible: root.seen.over; words: "Copy all of it"; glyph: "\u{F018F}"; onClicked: root.win.ask("plugins.said").then(text => { if (text) { Rt.copy(text); root.win.say("Copied.") } }) }
                    Press { visible: root.seen.over; glyph: "\u{F0156}"; hint: "Close"; onClicked: root.away = true }
                }
            }
            Rectangle { // only where the program itself says how far it is
                width: parent.width; height: 2; radius: 1
                color: Look.fade(Look.line, 0.5)
                opacity: !root.seen.over && root.seen.share !== null ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Look.quick } }
                Rectangle { height: 2; radius: 1; color: Look.accent; width: parent.width * (root.seen.share ?? 0); Behavior on width { enabled: Look.motion; NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } } }
            }
            Words { visible: root.seen.over && text; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 5; elide: Text.ElideRight; lineHeight: 1.2; font.pixelSize: 12; text: root.seen.bad ?? "" }
            Column {
                objectName: "work lines"
                readonly property var lines: root.seen.lines ?? []
                id: said
                width: parent.width; spacing: 2
                Repeater {
                    // Always the same room while it goes on, so that nothing below jumps.
                    model: root.seen.over ? Math.min(7, said.lines.length) : 7
                    Words { required property int index; width: said.width; mono: true; font.pixelSize: 10; elide: Text.ElideRight; text: said.lines[index] ?? " "; color: Look.fade(Look.dim, index === said.lines.length - 1 ? 1 : 0.6) }
                }
            }
        }
    }
}
