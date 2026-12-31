// Test scene. Let the real shell create a compact bar and an external Backing,
// then freeze each at the same point, independently of GPU / capture speed.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.core
import qs.parts
import qs.modules.common
import qs.modules.ii.overlay

ShellRoot {
    Component.onCompleted: { Ui.awake = true; GlobalStates.overlayOpen = true }
    PanelWindow {
        id: screen
        anchors { left: true; right: true; top: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        color: "#080808"
        Item {
            x: 240; y: 240; width: 400; height: 240
            Backing { id: back; tone: "#00ffff"; cut: 0 }
            Reveal {
                frame: back
                Rectangle { anchors.fill: parent; anchors.margins: 10; color: "#ff0000" }
            }
        }
        // Keep the entire panel and its glow inside the capture. Home content
        // varies with hardware and should never change the expected shutter.
        CompactBar { id: compact; x: 800; y: 240; height: 440; limit: 440 }
    }
    // A new place glides there, and nothing that is open moves for it.
    property int folds: 0
    property int steps: 0
    Connections { target: back; function onOpenChanged() { folds++ } }
    Connections { target: compact; function onOpenChanged() { folds++ } }
    Connections { target: Style; function onRadiusChanged() { steps++ } }
    IpcHandler {
        target: "test"
        function place(at: real): void { folds = 0; steps = 0; Settings.o.holoStyle = at }
        function glided(): void { console.info("glided to", Style.radius, "in", steps, "steps, folds", folds) }
        // The same edge at every place from modern to futuristic.
        function show(place: real, style: string, at: real): void {
            Settings.o.holoStyle = place
            Settings.o.holoReveal = style
            back.open = at
            compact.open = at
        }
        function sounds(): void {
            Settings.o.soundsHover = false
            Sounds.play("hover")
            Sounds.play("panel-open")
            Sounds.play("panel-open")
            Settings.o.soundVolumeWindows = 0
            Sounds.play("open")
            Settings.o.soundVolumeWindows = 1
            Sounds.play("open")
            Sounds.play("hover", true)
            Motion.game = true
            Sounds.play("alarm")
            Motion.game = false
            Settings.o.soundVolume = 0
            Sounds.play("note", true)
        }
    }
}
