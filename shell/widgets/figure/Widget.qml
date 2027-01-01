import QtQuick
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    reads: true
    readonly property string shape: opt("shape")
    readonly property string key: opt("shows")
    implicitWidth: opt("size"); implicitHeight: opt("size") * 0.94 + (words.visible ? 34 : 0)
    readonly property var inside: ({ cpu: Readings.level("cpu"), gpu: Readings.level("gpu"), memory: Readings.level("memory"), disk: Math.max(Readings.level("read"), Readings.level("write"), 0.15), battery: Readings.level("battery"), fan: Readings.level("fan"), light: Readings.level("light"), heat: Readings.level("heat") })
    Wire {
        id: wire
        width: parent.width; height: root.opt("size") * 0.94
        figure: root.shape
        behind: root.still
        tone: root.shape === "fox" && Readings.alarm(root.key) ? Theme.rose : root.tone
        level: Readings.level(root.key)
        parts: root.shape === "fox" ? null : root.inside
        labels: root.opt("names") && root.shape === "laptop"
        sparks: root.opt("sparks")
        swing: root.opt("turns") === "swing"
        // The pyramid turns as fast as the processor works.
        spin: root.opt("spin") * (root.shape === "pyramid" ? 1.2 : 1)
    }
    TapHandler { onDoubleTapped: wire.rebuild() }
    Item {
        id: words
        visible: root.opt("names") && root.shape !== "laptop"
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
        height: 34
        readonly property real part: Math.min(1, wire.built)
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            Label { sign: true; text: root.shape === "pyramid" ? "Processor" : root.key === "battery" ? "Power level" : Readings.names[root.key] ?? ""; px: 13; track: 3; color: Theme.fg }
            Label { text: root.shape === "pyramid" ? Readings.show("cpu") : wire.built < 1 ? Math.round(Readings.level(root.key) * words.part * 100) + "%" : Readings.show(root.key); px: 13; track: 3; color: Theme.fg }
        }
        Row {
            anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
            spacing: 3
            Repeater { model: 24; Rectangle { required property int index; width: 6; height: 5; color: index / 24 < Readings.level(root.shape === "pyramid" ? "cpu" : root.key) * words.part ? wire.tone : Qt.alpha(root.tone, 0.15) } }
        }
    }
}
