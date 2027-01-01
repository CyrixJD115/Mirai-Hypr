import QtQuick
import org.kde.layershell as Shell

// Above everything, on one screen. Compositors with layers know this one.
Window {
    id: root
    default property alias content: inside.data
    property string name            // of the screen
    screen: Qt.application.screens.find(s => s.name === root.name) ?? null
    // Qt puts it on the screen where its corner is, whatever was said before.
    x: screen?.virtualX ?? 0; y: screen?.virtualY ?? 0; width: screen?.width ?? 640; height: screen?.height ?? 480
    color: "transparent"
    property bool wanted: false
    property bool awake: false
    visible: wanted
    flags: Qt.FramelessWindowHint | (awake ? 0 : Qt.WindowTransparentForInput)
    Shell.Window.scope: "furarchy-pawprint"
    Shell.Window.layer: Shell.Window.LayerOverlay
    Shell.Window.anchors: Shell.Window.AnchorTop | Shell.Window.AnchorBottom | Shell.Window.AnchorLeft | Shell.Window.AnchorRight
    Shell.Window.exclusionZone: -1
    Shell.Window.keyboardInteractivity: awake ? Shell.Window.KeyboardInteractivityExclusive : Shell.Window.KeyboardInteractivityNone
    Item { id: inside; anchors.fill: parent }
}
