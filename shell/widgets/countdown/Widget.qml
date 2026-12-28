import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    implicitWidth: col.width; implicitHeight: col.height
    readonly property date goal: new Date(String(opt("date")).trim().replace(" ", "T"))
    readonly property real rest: Math.max(0, (goal - Clock.now) / 60000)
    readonly property bool wrong: isNaN(goal.getTime())
    Column {
        id: col
        spacing: 6
        Label { text: (root.rest > 0 ? "until " : "") + root.opt("name"); color: root.tone; font.pixelSize: 14; track: 2 }
        Label { visible: root.wrong; text: "Write the date like 2027-01-01 18:30"; color: Theme.rose }
        Row {
            visible: !root.wrong
            spacing: 18
            Repeater {
                model: [[Math.floor(root.rest / 1440), "days"], [Math.floor(root.rest / 60) % 24, "hours"], [Math.floor(root.rest) % 60, "minutes"]]
                Column {
                    required property var modelData
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: parent.modelData[0]; font.pixelSize: 46; font.weight: Font.ExtraLight; track: 0; color: Theme.fg }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: parent.modelData[1]; font.pixelSize: 10; track: 1.5 }
                }
            }
        }
    }
}
