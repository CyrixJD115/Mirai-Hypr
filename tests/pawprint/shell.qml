import QtQuick
import Quickshell
import Quickshell.Wayland

// A desk of plain colours for tests/pawprint.sh.
ShellRoot {
    component Bar: PanelWindow {
        required property var modelData
        screen: modelData
        WlrLayershell.namespace: "furarchy-panel:small-bar"
        anchors { left: true; right: true; top: true }
        implicitHeight: 40; color: "#203040"
        Rectangle { x: 100; y: 10; width: 20; height: 20; color: "#ffffff" }
    }
    component Ground: PanelWindow {
        required property var modelData
        screen: modelData
        WlrLayershell.namespace: "furarchy-desktop"
        WlrLayershell.layer: WlrLayer.Background
        exclusionMode: ExclusionMode.Ignore
        anchors { left: true; right: true; top: true; bottom: true }
        color: modelData.name === "HEADLESS-2" ? "#000080" : "#800000"
    }
    Variants { model: Quickshell.screens; Ground {} }
    Variants { model: Quickshell.screens; Bar {} }
    FloatingWindow {
        title: "Green"; implicitWidth: 400; implicitHeight: 300; color: "#00c000"
        Rectangle { width: 40; height: 40; color: "#0000ff"; NumberAnimation on x { from: 0; to: 360; duration: 1000; loops: Animation.Infinite } }
        // Hard to compress, as real films are.
        Image { y: 220; width: 200; height: 80; source: Quickshell.env("NOISE") ?? ""; NumberAnimation on x { from: 0; to: 200; duration: 700; loops: Animation.Infinite } }
    }
    FloatingWindow { title: "Yellow"; implicitWidth: 300; implicitHeight: 200; color: "#c0c000" }
}
