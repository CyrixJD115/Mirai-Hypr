import QtQuick
import org.kde.layershell as Shell

// In the middle of an edge, only as large as the pill.
Window {
    id: root
    default property alias content: inside.data
    property string name
    property string edge: "bottom"
    property real off: 10
    property size room: Qt.size(372, 60)
    /// Keys are only for the count: while it films they belong to what is filmed.
    property bool keys: false
    screen: Qt.application.screens.find(s => s.name === root.name) ?? null
    x: (screen?.virtualX ?? 0) + 40; y: (screen?.virtualY ?? 0) + 40
    // The glow has some room, and the edge its distance.
    width: room.width + 28; height: room.height + 14 + off
    color: "transparent"
    flags: Qt.FramelessWindowHint
    Shell.Window.scope: "furarchy-pawprint-pill"
    Shell.Window.layer: Shell.Window.LayerOverlay
    Shell.Window.anchors: edge === "top" ? Shell.Window.AnchorTop : Shell.Window.AnchorBottom
    Shell.Window.exclusionZone: -1
    Shell.Window.keyboardInteractivity: keys ? Shell.Window.KeyboardInteractivityExclusive : Shell.Window.KeyboardInteractivityNone
    Item { id: inside; x: 14; y: root.edge === "top" ? root.off : 14; width: root.room.width; height: root.room.height }
}
