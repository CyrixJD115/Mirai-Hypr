pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.core
import qs.parts
import qs.services as II

// The start menu beside its emblem, on whichever edge the panel is. A layer of
// its own keeps the panel's input small. It holds the keyboard only while open,
// also when folding up takes a little longer.
PanelWindow {
    id: root
    required property var host
    property bool open: false
    property real centre: 0 // of the emblem, along the edge
    property int rows: 1
    readonly property int wide: host.screen?.width ?? 1
    readonly property int tall: host.screen?.height ?? 1
    // What the other panels take is left to them.
    function clear(edge) { return edge === host.edge ? Math.ceil(host.depth) + 8 : Math.ceil(Panels.reach(host.screenName, edge)) + 12 }
    readonly property int leftGap: clear("left")
    readonly property int rightGap: clear("right")
    readonly property int topGap: clear("top")
    readonly property int bottomGap: clear("bottom")
    readonly property bool blocked: GlobalStates.screenLocked || GlobalStates.sessionOpen ||
        GlobalStates.overviewOpen || GlobalStates.overlayOpen || GlobalStates.sidebarRightOpen ||
        GlobalStates.sidebarLeftOpen || Ui.launcher !== "" || Ui.themes !== "" || Panels.editing || !host.visible
    onBlockedChanged: if (blocked) open = false

    function toggle(item) {
        if (open) { open = false; return }
        Ui.close()
        if (blocked) return
        const p = item.mapToItem(null, item.width / 2, item.height / 2), at = host.toScreen(p.x, p.y)
        centre = host.vertical ? at.y : at.x
        // Keep the search field still during typing and pinning.
        const columns = Math.max(1, Math.floor((implicitWidth - 44) / 98))
        rows = Math.min(3, Math.max(1, Math.ceil(II.TaskbarApps.pins.length / columns)))
        open = true
    }

    screen: host.screen
    visible: !GlobalStates.screenLocked && (open || !frame.gone)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "furarchy-panel-start"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: Region { item: root.open ? frame : null }
    implicitWidth: Math.max(1, Math.min(548, wide - leftGap - rightGap))
    implicitHeight: Math.max(1, Math.min(308 + rows * 88, tall - topGap - bottomGap))
    function between(low, high) { return Math.round(Math.max(low, Math.min(high, centre - (host.vertical ? implicitHeight : implicitWidth) / 2))) }
    anchors { top: true; left: true }
    margins {
        left: root.host.edge === "left" ? root.leftGap : root.host.edge === "right" ? root.wide - root.implicitWidth - root.rightGap
            : root.between(root.leftGap, root.wide - root.implicitWidth - root.rightGap)
        top: root.host.edge === "top" ? root.topGap : root.host.edge === "bottom" ? root.tall - root.implicitHeight - root.bottomGap
            : root.between(root.topGap, root.tall - root.implicitHeight - root.bottomGap)
    }
    onOpenChanged: {
        ready = false
        host.hold(root, open)
        if (open && loader.item) loader.item.reset()
    }
    Component.onDestruction: host?.hold(root, false)
    // The compositor must know the window before it can keep the clicks on it.
    property bool ready: false
    Timer { interval: 60; running: root.open; onTriggered: root.ready = true }
    HyprlandFocusGrab { windows: [root]; active: root.open && root.ready; onCleared: root.open = false }
    Surface {
        id: frame
        anchors.fill: parent
        open: 0; shown: root.open
        sound: "menu"; body: 0.98; cut: 18
        flat: !root.host.vertical
        duration: Math.min(300, Motion.panelMs)
        Loader {
            id: loader
            anchors.fill: parent
            active: root.visible
            sourceComponent: StartMenu { onDismissed: root.open = false; onEdits: Panels.edit(root.host.pid, "", root.host.screenName) }
            onLoaded: item.reset()
        }
    }
}
