import QtQuick
import qs.core
import qs.panel

Part {
    id: root
    readonly property string style: opt("style")
    readonly property real size: Math.round(host.thick * (style === "slice" ? 0.52 : 0.46))
    readonly property real along: style === "slice" ? Math.round(size * 0.29) + 6 : style === "dot" ? 8 : 7
    implicitWidth: vertical ? size : along
    implicitHeight: vertical ? along : size
    Row {
        anchors.centerIn: parent
        visible: root.style !== "dot"
        spacing: 3
        rotation: (root.vertical ? 90 : 0) + (root.style === "slice" ? 17 : 0)
        Repeater {
            model: root.style === "slice" ? 2 : 1
            Rectangle {
                required property int index
                antialiasing: root.style === "slice"
                width: 1; height: root.size
                gradient: Gradient {
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 0.25; color: Qt.alpha(index ? root.tone : Theme.dim, 0.75) }
                    GradientStop { position: 0.75; color: Qt.alpha(index || root.style === "line" ? root.tone : Theme.dim, 0.75) }
                    GradientStop { position: 1; color: "transparent" }
                }
            }
        }
    }
    Rectangle { visible: root.style === "dot"; anchors.centerIn: parent; width: 4; height: 4; rotation: 45; antialiasing: true; color: Qt.alpha(root.tone, 0.8) }
}
