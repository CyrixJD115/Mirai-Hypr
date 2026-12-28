pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.core
import qs.parts
import qs.services as II

// A separate layer keeps the dock's input region small. Only hold keyboard
// focus while open, even when the closing animation takes a little longer.
PanelWindow {
    id: root
    required property var dock
    property bool open: false
    property real center: 0
    property int rows: 1
    readonly property int edge: Math.ceil(dock.startOffset) + 8
    readonly property int wide: dock.modelData.width
    readonly property int tall: dock.modelData.height
    readonly property bool blocked: GlobalStates.screenLocked || GlobalStates.sessionOpen ||
        GlobalStates.overviewOpen || GlobalStates.overlayOpen || GlobalStates.sidebarRightOpen ||
        GlobalStates.sidebarLeftOpen || Ui.launcher !== "" || Ui.themes !== "" || !dock.visible
    onBlockedChanged: if (blocked) open = false

    function toggle(item) {
        if (open) { open = false; return }
        Ui.close()
        if (blocked) return
        const p = item.mapToItem(dock.contentItem, item.width / 2, item.height / 2)
        center = dock.upright ? p.y : p.x
        // Keep the search field still during typing and pinning.
        const columns = Math.max(1, Math.floor((implicitWidth - 44) / 98))
        rows = Math.min(3, Math.max(1, Math.ceil(II.TaskbarApps.pins.length / columns)))
        open = true
    }

    screen: dock.modelData
    visible: !GlobalStates.screenLocked && (open || !frame.gone)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "furarchy-dock-start"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: Region { item: root.open ? frame : null }
    implicitWidth: Math.max(1, Math.min(548, wide - (dock.upright ? edge : 12) - 12))
    implicitHeight: Math.max(1, Math.min(308 + rows * 88, tall - (dock.upright ? 12 : edge) - 52))
    anchors { top: true; left: true }
    margins {
        left: root.dock.side === "left" ? root.edge : root.dock.side === "right" ? root.wide - root.implicitWidth - root.edge
            : Math.round(Math.max(12, Math.min(root.wide - root.implicitWidth - 12, root.center - root.implicitWidth / 2)))
        top: root.dock.upright ? Math.round(Math.max(52, Math.min(root.tall - root.implicitHeight - 12, root.center - root.implicitHeight / 2)))
            : root.tall - root.implicitHeight - root.edge
    }
    onOpenChanged: {
        ready = false
        if (open && loader.item) loader.item.reset()
    }
    property bool ready: false
    Timer {
        interval: 60; running: root.open
        onTriggered: root.ready = true
    }
    HyprlandFocusGrab {
        windows: [root]
        active: root.open && root.ready
        onCleared: root.open = false
    }
    Surface {
        id: frame
        anchors.fill: parent
        open: 0; shown: root.open
        sound: "menu"; body: 0.98; cut: 18
        duration: Math.min(300, Motion.panelMs)
        Loader {
            id: loader
            anchors.fill: parent
            active: root.visible
            sourceComponent: StartMenu { onDismissed: root.open = false }
            onLoaded: item.reset()
        }
    }
}
