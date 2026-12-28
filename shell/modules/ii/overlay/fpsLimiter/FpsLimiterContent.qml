import QtQuick
import Quickshell.Hyprland
import qs.core
import qs.parts
import qs.modules.common.widgets as C
import qs.modules.ii.overlay

// Shared by the compact bar and its detachable frame controls.
OverlayBackground {
    id: root
    implicitWidth: 320
    implicitHeight: content.implicitHeight + 16
    Component.onCompleted: Hyprland.refreshMonitors()

    Column {
        id: content
        width: parent.width - 16
        anchors.centerIn: parent
        spacing: 9
        Label { text: GameDisplay.rate; color: Theme.neon; track: 0; width: parent.width }
        FrameChoices {
            setting: "gameHud"
            options: [["off", "visibility_off", "HUD off"], ["fps", "speed", "FPS"], ["detail", "monitoring", "Details"]]
        }
        Label { text: GameDisplay.limit; color: Theme.amber; track: 0; width: parent.width }
        FrameChoices {
            setting: "gameCap"
            options: [["off", "all_inclusive", "Off"], ["refresh", "sync", "Hz"], ["half", "contrast", "Half"], ["vrr", "remove", "Hz − 3"], ["custom", "tune", "Custom"]]
        }
        Row {
            spacing: 10
            visible: Settings.o.gameCap === "custom"
            C.ToolbarTextField {
                id: fps
                width: content.width - 50; height: 36
                text: Settings.o.gameFps.toString()
                placeholderText: "10–1000 FPS"
                validator: IntValidator { bottom: 10; top: 1000; locale: "C" }
                inputMethodHints: Qt.ImhDigitsOnly
                function apply() {
                    if (acceptableInput && /^[0-9]+$/.test(text)) Settings.o.gameFps = Number(text)
                    focus = false
                }
                onAccepted: apply()
            }
            Glyph { symbol: "check"; enabled: fps.acceptableInput && /^[0-9]+$/.test(fps.text); onClicked: fps.apply() }
        }
        Label {
            width: parent.width; wrapMode: Text.Wrap; track: 0
            text: Settings.o.gameScope ? "Restart Gamescope for cap changes. Enable VSync in the game."
                : "Launch with Den and a counter or cap enabled for live changes."
        }
    }
}
