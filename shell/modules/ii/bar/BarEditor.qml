import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.core
import qs.parts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Beside the bar while it is edited: the parts that are not in it, and its shape.
PanelWindow {
    id: root
    readonly property var bar: Config.options.bar
    readonly property var spare: BarLayout.parts.filter(p => (!p.key || !BarLayout.isOn(p.name)) && !(bar.vertical && p.flat))
    screen: Quickshell.screens.find(s => s.name === Ui.focused) ?? Quickshell.screens[0]
    anchors { top: !bar.vertical && !bar.bottom; bottom: !bar.vertical && bar.bottom; left: bar.vertical && !bar.bottom; right: bar.vertical && bar.bottom }
    margins { top: 14; bottom: 14; left: 14; right: 14 }
    implicitWidth: 620
    implicitHeight: all.implicitHeight + 44
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.namespace: "furarchy-panel"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    component Line: Row {
        default property alias of: choices.children
        property alias text: name.text
        spacing: 8
        Label { id: name; width: 96; height: 28 }
        Row { id: choices; spacing: 2 }
    }

    Holo {
        anchors.fill: parent
        unfold: true; cut: 20; sound: "panel"
        focus: true
        Keys.onEscapePressed: BarLayout.editing = false
        Column {
            id: all
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 22 }
            spacing: 12
            Title { width: parent.width; text: "Edit the bar"; side: "Drag the parts · × puts one away" }
            Flow {
                width: parent.width
                spacing: 6
                Repeater {
                    model: root.spare
                    Toggle { required property var modelData; symbol: modelData.icon; text: modelData.title; onClicked: Qt.callLater(BarLayout.add, modelData.name) }
                }
            }
            Column {
                spacing: 2
                Line {
                    text: "Place"
                    Repeater {
                        model: [["Top", false, false], ["Bottom", false, true], ["Left", true, false], ["Right", true, true]]
                        TextButton {
                            required property var modelData
                            text: modelData[0]; on: root.bar.vertical === modelData[1] && root.bar.bottom === modelData[2]
                            onClicked: { root.bar.bottom = modelData[2]; root.bar.vertical = modelData[1] }
                        }
                    }
                }
                Line {
                    text: "Shape"
                    Repeater {
                        model: ["Hug", "Floating", "Plain"]
                        TextButton { required property string modelData; required property int index; text: modelData; on: root.bar.cornerStyle === index; onClicked: root.bar.cornerStyle = index }
                    }
                }
                Line {
                    text: "Thickness"
                    Item { width: 10; height: 28 }
                    Slide { width: 220; height: 28; value: (root.bar.thickness - 32) / 40; onMoved: v => root.bar.thickness = 32 + Math.round(v * 20) * 2 }
                    Label { width: 80; height: 28; text: "  " + root.bar.thickness + " px" }
                }
                Line {
                    text: "Look"
                    TextButton { text: "Background"; on: root.bar.showBackground; onClicked: root.bar.showBackground = !root.bar.showBackground }
                    TextButton { text: "Groups"; on: !root.bar.borderless; onClicked: root.bar.borderless = !root.bar.borderless }
                    TextButton { text: "Hides itself"; on: root.bar.autoHide.enable; onClicked: root.bar.autoHide.enable = !root.bar.autoHide.enable }
                }
                Line {
                    text: "Sidebars"
                    TextButton { text: "Swap sides"; on: BarLayout.swapped; onClicked: root.bar.swapSides = !root.bar.swapSides }
                }
            }
            Item {
                width: parent.width; height: 28
                Row {
                    TextButton { text: "Undo all"; onClicked: BarLayout.revert() }
                    TextButton { text: "Usual order"; onClicked: BarLayout.reset() }
                }
                TextButton { anchors.right: parent.right; text: "Done"; on: true; onClicked: BarLayout.editing = false }
            }
        }
    }
}
