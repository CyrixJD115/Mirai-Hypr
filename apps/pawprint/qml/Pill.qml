import QtQuick
import Rt
import "../den"

// The film, small: its clock, its size, and how to hold and end it.
Item {
    id: root
    property Filming reel
    property var win
    width: reel.pill.width; height: reel.pill.height
    focus: true
    function time(ms) { const s = Math.floor(ms / 1000), p = n => String(n).padStart(2, "0"); return (s >= 3600 ? Math.floor(s / 3600) + ":" : "") + p(Math.floor(s / 60) % 60) + ":" + p(s % 60) }
    function bytes(n) { return n >= 1e9 ? (n / 1e9).toFixed(2) + " GB" : n >= 1e6 ? (n / 1e6).toFixed(1) + " MB" : Math.round(n / 1e3) + " kB" }
    property real a: 0
    Component.onCompleted: a = 1
    Behavior on a { NumberAnimation { duration: Look.opening * 0.7 } }
    Keys.onEscapePressed: if (reel.counting) reel.cancel()
    Keys.onSpacePressed: if (reel.counting) reel.go()
    Keys.onReturnPressed: if (reel.counting) reel.go()
    Frame { anchors.fill: parent; a: root.a; solid: 0.94; tone: root.reel.counting || root.reel.working ? Look.accent : root.reel.hold ? Look.tone("amber") : Look.danger }
    Row { // before it begins
        visible: root.reel.counting
        x: 18; anchors.verticalCenter: parent.verticalCenter; spacing: 14
        Small { anchors.verticalCenter: parent.verticalCenter; text: root.reel.count; mono: true; px: 26; color: Look.accent; width: 26 }
        Small { anchors.verticalCenter: parent.verticalCenter; width: root.width - 206; wrapMode: Text.WordWrap; px: 11; color: Look.dim; text: root.reel.hidden ? "All of it is filmed, so this goes. End it with the same shortcut, or in the island." : "It begins in a moment" }
    }
    Row {
        visible: root.reel.counting
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        spacing: 4
        Press { objectName: "skip"; words: "Now"; tone: "main"; onClicked: root.reel.go() }
        Press { objectName: "cancel"; glyph: "\u{F0156}"; Accessible.name: "Cancel"; implicitHeight: 32; onClicked: root.reel.cancel() }
    }
    Row {
        visible: root.reel.on && !root.reel.working || root.reel.starting
        x: 18; anchors.verticalCenter: parent.verticalCenter; spacing: 12
        Rectangle { // beats with the seconds of the film
            id: heart
            anchors.verticalCenter: parent.verticalCenter
            width: 12; height: 12; radius: 6
            color: root.reel.hold ? Look.tone("amber") : Look.danger
            readonly property int second: Math.floor(root.reel.ms / 1000)
            onSecondChanged: if (Look.motion && !root.reel.hold) beat.restart()
            Rectangle { id: halo; anchors.centerIn: parent; width: 12; height: 12; radius: width / 2; color: "transparent"; opacity: 0; border { width: 2; color: heart.color } }
            ParallelAnimation { id: beat; NumberAnimation { target: halo; property: "scale"; from: 1; to: 2.4; duration: Look.slow * 2; easing.type: Easing.OutCubic } NumberAnimation { target: halo; property: "opacity"; from: 0.8; to: 0; duration: Look.slow * 2 } }
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            Small { objectName: "clock"; mono: true; px: 19; text: root.time(root.reel.ms); Accessible.name: "Length of the film" }
            Small { mono: true; px: 10; color: Look.dim; text: (root.reel.hold ? "held · " : "") + root.bytes(root.reel.o.bytes ?? 0) }
        }
    }
    Row {
        visible: root.reel.on && !root.reel.working || root.reel.starting
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        spacing: 6
        Glyph { anchors.verticalCenter: parent.verticalCenter; size: 15; rightPadding: 8; color: Look.dim; text: ({ none: "\u{F0581}", microphone: "\u{F036C}", both: "\u{F036C}" })[root.reel.o.sound] ?? "\u{F057E}"; Accessible.name: "Sound: " + root.reel.o.sound }
        Press { objectName: "hold"; glyph: root.reel.hold ? "\u{F040A}" : "\u{F03E4}"; Accessible.name: root.reel.hold ? "Go on" : "Pause"; implicitHeight: 32; onClicked: root.reel.pause() }
        Press { objectName: "stop"; glyph: "\u{F04DB}"; words: "Stop"; tone: "danger"; onClicked: root.reel.stop() }
    }
    Row { // the file is being made
        visible: root.reel.working
        x: 18; anchors.verticalCenter: parent.verticalCenter; spacing: 14
        Small { anchors.verticalCenter: parent.verticalCenter; px: 13; text: "Making the film" }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 130; height: 4; radius: 2; color: Look.fade(Look.line, 0.6)
            Rectangle { width: parent.width * (root.reel.o.done ?? 0); height: 4; radius: 2; color: Look.accent; Behavior on width { NumberAnimation { duration: Look.quick } } }
        }
        Small { anchors.verticalCenter: parent.verticalCenter; mono: true; px: 12; color: Look.dim; text: Math.round((root.reel.o.done ?? 0) * 100) + "%" }
    }
}
