import QtQuick
import org.kde.layershell as Shell

// A whole screen that lets everything through: the pointer, and what is below.
Window {
    id: root
    default property alias content: inside.data
    property string name
    screen: Qt.application.screens.find(s => s.name === root.name) ?? null
    x: screen?.virtualX ?? 0; y: screen?.virtualY ?? 0; width: screen?.width ?? 640; height: screen?.height ?? 480
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.WindowTransparentForInput
    Shell.Window.scope: "furarchy-pawprint-rim"
    Shell.Window.layer: Shell.Window.LayerOverlay
    Shell.Window.anchors: Shell.Window.AnchorTop | Shell.Window.AnchorBottom | Shell.Window.AnchorLeft | Shell.Window.AnchorRight
    Shell.Window.exclusionZone: -1
    Shell.Window.keyboardInteractivity: Shell.Window.KeyboardInteractivityNone
    Item { id: inside; anchors.fill: parent }
}
