import QtQuick

// The same without layers: a window that fills the screen.
Window {
    id: root
    default property alias content: inside.data
    property string name
    screen: Qt.application.screens.find(s => s.name === root.name) ?? null
    // Qt puts it on the screen where its corner is, whatever was said before.
    x: screen?.virtualX ?? 0; y: screen?.virtualY ?? 0; width: screen?.width ?? 640; height: screen?.height ?? 480
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    property bool wanted: false
    property bool awake: false
    visibility: awake && wanted ? Window.FullScreen : Window.Hidden
    Item { id: inside; anchors.fill: parent }
}
