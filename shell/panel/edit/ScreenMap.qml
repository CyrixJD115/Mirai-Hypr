import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.panel
import qs.modules.common.widgets

// The screens as they stand, with the panel where it is. A click puts it on one
// or takes it away; one has to stay.
Item {
    id: root
    required property string pid
    readonly property var all: Array.from(Quickshell.screens)
    readonly property var on: { Panels.layout; return Edit.screensOf(pid) }
    readonly property real leftmost: Math.min(...all.map(s => s.x))
    readonly property real topmost: Math.min(...all.map(s => s.y))
    readonly property real wide: Math.max(...all.map(s => s.x + s.width)) - leftmost
    readonly property real high: Math.max(...all.map(s => s.y + s.height)) - topmost
    readonly property real scaled: Math.min(width / wide, 90 / high)
    implicitHeight: Math.max(44, high * scaled) + 4
    Repeater {
        model: root.all
        Rectangle {
            id: one
            radius: Style.between(0, 7)
            objectName: "screen:" + modelData.name
            required property var modelData
            readonly property bool has: root.on.includes(modelData.name)
            x: (root.width - root.wide * root.scaled) / 2 + (modelData.x - root.leftmost) * root.scaled + 2
            y: (modelData.y - root.topmost) * root.scaled + 2
            width: modelData.width * root.scaled - 4; height: Math.max(36, modelData.height * root.scaled - 4)
            color: Qt.alpha(Theme.neon, has ? 0.16 : area.containsMouse ? 0.08 : 0.02)
            border { width: 1; color: Qt.alpha(has ? Theme.neon : Theme.steel, has ? 0.9 : 0.8) }
            Behavior on color { ColorAnimation { duration: Theme.fast } }
            Label { anchors { fill: parent; margins: 4 } horizontalAlignment: Text.AlignHCenter; text: one.modelData.name; track: 0.3; color: one.has ? Theme.neon : Theme.dim }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const name = one.modelData.name, next = one.has ? root.on.filter(n => n !== name) : [...root.on, name]
                    if (!next.length) return Sounds.play("off")
                    Sounds.play(one.has ? "off" : "on")
                    Panels.setScreens(root.pid, next)
                    if (one.has && Panels.editScreen === name) Panels.editScreen = next[0]
                }
            }
            MouseArea { // the main one, for panels that go by it
                id: star
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                width: Math.min(32, parent.width); height: parent.height / 2
                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: { Sounds.play("press"); Panels.setMain(one.modelData.name) }
                MaterialSymbol {
                    readonly property bool main: one.modelData.name === Panels.mainScreen
                    anchors.centerIn: parent
                    text: "star"; fill: main ? 1 : 0; iconSize: 15
                    color: main ? Theme.amber : star.containsMouse ? Theme.fg : Theme.dim
                }
            }
        }
    }
}
