import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.core

// A centred panel that closes on Escape or a click outside it.
PanelWindow {
    id: root
    default property alias content: body.content
    property bool ready: false
    property bool shown: true      // false folds it up; `folded` when that is done
    signal folded()
    signal dismissed()
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "furarchy-panel"
    WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    HyprlandFocusGrab { windows: [root]; active: root.ready && root.shown; onCleared: root.dismissed() }
    Timer { interval: 60; running: true; onTriggered: root.ready = true }
    Surface {
        id: body
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.dismissed()
        Trace { z: 1; anchors { top: parent.top; horizontalCenter: parent.horizontalCenter } width: parent.width * 0.7 }
        unfold: true; cut: 26; sound: "panel"
        shown: root.shown
        onClosed: root.folded()
    }
}
