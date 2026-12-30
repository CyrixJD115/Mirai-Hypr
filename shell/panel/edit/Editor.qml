import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.core
import qs.panel
import qs.services

// While panels are edited: a drawer that makes room for itself, and over every
// screen a layer for what floats there: the settings, the ruler, what is dragged.
Scope {
    id: root
    readonly property var here: Quickshell.screens.find(s => s.name === Panels.editScreen) ?? Quickshell.screens[0]

    // The room pushes the other panels aside, and Hyprland does not tell.
    Timer { id: moved; interval: 350; running: true; onTriggered: { HyprlandData.updateLayers(); again.start() } }
    Timer { id: again; interval: 700; onTriggered: HyprlandData.updateLayers() }
    Connections { target: Panels; function onLayoutChanged() { moved.restart() } function onEditScreenChanged() { moved.restart() } }
    Connections { target: Edit; function onRightSideChanged() { moved.restart() } }

    PanelWindow { // only makes the windows move over
        screen: root.here
        anchors { top: true; bottom: true; left: !Edit.rightSide; right: Edit.rightSide }
        implicitWidth: 1
        exclusiveZone: Edit.wide
        color: "transparent"
        mask: Region {}
        WlrLayershell.namespace: "furarchy-panel-edit-room"
    }
    Variants {
        model: Quickshell.screens
        Overlay {}
    }
}
