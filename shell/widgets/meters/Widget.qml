import QtQuick
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    reads: true
    readonly property var keys: [1, 2, 3, 4, 5, 6, 7, 8].map(i => opt("row" + i)).filter(k => k !== "none")
    hears: keys.includes("sound")
    implicitWidth: opt("width"); implicitHeight: all.height
    Column {
        id: all
        width: parent.width; spacing: 12
        Repeater {
            model: root.keys
            Item {
                id: one
                required property string modelData
                required property int index
                readonly property color ink: Readings.alarm(modelData) ? Theme.rose : root.tone
                property real v: 0
                readonly property real real: Readings.level(modelData)
                onRealChanged: v = real
                Component.onCompleted: v = real
                Behavior on v { NumberAnimation { duration: Settings.o.motion ? 700 : 0; easing.type: Easing.OutCubic } }
                width: all.width; height: 30
                Label { sign: true; text: Readings.names[one.modelData] ?? ""; px: 10; track: 2 }
                Label { anchors.right: parent.right; text: Readings.show(one.modelData); px: 11; track: 0; color: Theme.fg }
                Rectangle { // a plain bar where nothing is cut, and a scale of marks after that
                    visible: !marks.visible
                    y: 19; width: parent.width; height: 5; radius: 2.5; color: Qt.alpha(one.ink, 0.16)
                    Rectangle { width: Math.max(parent.height, parent.width * one.v); height: parent.height; radius: 2.5; color: Theme.heat(one.ink, one.v, one.modelData); visible: one.v > 0 }
                }
                Row {
                    id: marks
                    visible: Style.cut > 0
                    y: 18; spacing: 2
                    Repeater { model: 60; Rectangle { required property int index; width: all.width / 60 - 2; height: 7; transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.4, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) } color: index / 60 < one.v ? Theme.heat(one.ink, index / 60, one.modelData) : Qt.alpha(one.ink, 0.12); opacity: index / 60 < one.v ? 0.55 + 0.45 * index / 60 : 1 } }
                }
            }
        }
    }
}
