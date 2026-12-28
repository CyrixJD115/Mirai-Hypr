import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    readonly property string shape: opt("shape")
    readonly property bool round: shape === "ring"
    // Both halves use the same sound, low notes in the middle.
    readonly property int count: round ? 56 : 28
    implicitWidth: round ? opt("height") * 2.4 : opt("width"); implicitHeight: round ? implicitWidth : opt("height")
    hears: true
    function level(i) { const n = i % 28; return (Live.bars[n < 14 ? 13 - n : n - 14] ?? 0) / 100 }
    Repeater {
        model: root.count
        Rectangle {
            required property int index
            readonly property real long: Math.max(3, root.level(index) * (root.round ? root.height * 0.22 : root.height))
            readonly property real a: index / root.count * 360
            width: root.round ? root.width * 0.018 : root.width / root.count * 0.55; height: long; radius: width / 2
            x: root.round ? root.width / 2 - width / 2 : (index + 0.5) * root.width / root.count - width / 2
            y: root.round ? root.height * 0.24 - height : root.shape === "bars" ? root.height - height : (root.height - height) / 2
            transform: Rotation { origin.x: width / 2; origin.y: root.height / 2 - y; angle: root.round ? a : 0 }
            color: Qt.tint(root.tone, Qt.alpha(Theme.violet, Math.abs(index % 28 - 13.5) / 16))
            Behavior on height { NumberAnimation { duration: 60 } }
        }
    }
}
