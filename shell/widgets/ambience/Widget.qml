import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    readonly property bool watching: seen && Ambience.on
    property bool counted: false
    onWatchingChanged: count(watching)
    Component.onCompleted: count(watching)
    Component.onDestruction: count(false)
    function count(on) { if (on !== counted) { counted = on; Ambience.watchers += on ? 1 : -1 } }
    function time(s) { return Math.floor(s / 60) + ":" + String(Math.floor(s % 60)).padStart(2, "0") }
    implicitWidth: opt("width"); implicitHeight: col.height
    Column {
        id: col
        width: parent.width
        spacing: 8
        Title { width: parent.width; text: "Ambience"; tone: root.tone; side: !Ambience.on ? "off" : Ambience.hushed ? "resting" : Ambience.others && Ambience.beside < 1 ? "softer, beside others" : "playing" }
        Item {
            width: parent.width; height: 36
            Glyph { id: play; anchors.verticalCenter: parent.verticalCenter; symbol: Ambience.on ? "pause" : "play_arrow"; size: 22; on: Ambience.on; tone: root.tone; onClicked: Ambience.toggle() }
            Label { anchors { left: play.right; leftMargin: 12; right: back.left; verticalCenter: parent.verticalCenter } text: Ambience.title; font.pixelSize: 15; track: 0.5; color: Theme.fg }
            Glyph { id: back; anchors { right: next.left; verticalCenter: parent.verticalCenter } symbol: "chevron_left"; size: 18; enabled: Ambience.packs.length > 1; onClicked: Ambience.next(-1) }
            Glyph { id: next; anchors { right: parent.right; verticalCenter: parent.verticalCenter } symbol: "chevron_right"; size: 18; enabled: Ambience.packs.length > 1; onClicked: Ambience.next(1) }
        }
        Item { // where it is in the piece
            visible: root.opt("place"); width: parent.width; height: 26
            Slide { width: parent.width; tone: root.tone; enabled: Ambience.length > 0; value: Ambience.length > 0 ? Ambience.at / Ambience.length : 0; onMoved: v => Ambience.seek(v * Ambience.length) }
            Label { anchors.bottom: parent.bottom; text: root.time(Ambience.at); font.pixelSize: 9; track: 0 }
            Label { anchors { bottom: parent.bottom; right: parent.right } text: root.time(Ambience.length); font.pixelSize: 9; track: 0 }
        }
        component Line: Item {
            property alias name: word.text
            property alias value: slide.value
            property alias live: slide.live
            signal moved(real v)
            width: col.width; height: 20
            Label { id: word; width: 64; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 11; track: 0.3; color: Theme.fg }
            Slide { id: slide; tone: root.tone; anchors { left: word.right; right: much.left; rightMargin: 8; verticalCenter: parent.verticalCenter } onMoved: v => parent.moved(Math.round(v * 100) / 100) }
            Label { id: much; width: 28; anchors { right: parent.right; verticalCenter: parent.verticalCenter } horizontalAlignment: Text.AlignRight; text: Math.round(slide.now * 100); font.pixelSize: 11; track: 0 }
        }
        Line { name: "Volume"; value: Settings.o.ambienceVolume; onMoved: v => Settings.o.ambienceVolume = v }
        Repeater {
            model: root.opt("layers") ? ["ambienceLow", "ambienceMid", "ambienceHigh"] : []
            Line { required property string modelData; required property int index; name: "Layer " + (index + 1); value: Settings.o[modelData]; live: Math.min(1, Ambience.heard[index] * 3 / Math.max(0.05, Ambience.levels[index])); onMoved: v => Settings.o[modelData] = v }
        }
        Line { visible: root.opt("sounds"); name: "Sounds"; value: Settings.o.soundVolume; onMoved: v => Settings.o.soundVolume = v }
        Row {
            spacing: 6
            TextButton { pad: 0; size: 10; text: Settings.o.ambienceLive ? "Follows you" : "Whole piece"; on: Settings.o.ambienceLive; onClicked: Settings.o.ambienceLive = !Settings.o.ambienceLive }
            TextButton { size: 10; text: ({ silent: "Silent beside others", same: "Same beside others" })[Settings.o.ambienceOthers] ?? "Softer beside others"; onClicked: { const all = ["softer", "same", "silent"]; Settings.o.ambienceOthers = all[(all.indexOf(Settings.o.ambienceOthers) + 1) % 3] } }
        }
    }
}
