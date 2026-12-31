import QtQuick
import qs.core
import qs.parts
import qs.panel

// A small screen: click the edge the panel is to go to.
Item {
    id: root
    property string edge: "top"
    property real part: 1 // how much of the edge it takes
    property string align: "center"
    signal chosen(string edge)
    implicitHeight: 104
    Rectangle {
        id: screen
        radius: Style.between(0, 10)
        anchors.horizontalCenter: parent.horizontalCenter
        width: 178; height: 100
        color: Qt.alpha(Theme.neon, 0.03)
        border { width: 1; color: Qt.alpha(Theme.neon, 0.35) }
        Repeater {
            model: ["top", "bottom", "left", "right"]
            Item {
                id: side
                objectName: "edge:" + modelData
                required property string modelData
                readonly property bool tall: modelData === "left" || modelData === "right"
                x: modelData === "right" ? screen.width - width : 0
                y: modelData === "bottom" ? screen.height - height : tall ? 32 : 0
                width: tall ? 56 : screen.width; height: tall ? screen.height - 64 : 32
                Rectangle {
                    radius: Style.between(0, 6)
                    anchors { fill: parent; margins: 3 }
                    color: Qt.alpha(Theme.neon, area.containsMouse ? 0.12 : 0)
                    Behavior on color { ColorAnimation { duration: Theme.fast } }
                }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: Sounds.play("hover"); onClicked: { Sounds.play("press"); root.chosen(side.modelData) } }
            }
        }
        Rectangle { // it goes over to there
            readonly property bool tall: root.edge === "left" || root.edge === "right"
            readonly property real lead: ({ start: 0, end: 1 })[root.align] ?? 0.5
            width: tall ? 9 : (screen.width - 8) * root.part; height: tall ? (screen.height - 8) * root.part : 9
            x: tall ? (root.edge === "right" ? screen.width - width - 4 : 4) : 4 + (screen.width - 8 - width) * lead
            y: tall ? 4 + (screen.height - 8 - height) * lead : root.edge === "bottom" ? screen.height - height - 4 : 4
            color: Theme.amber
            component Move: Behavior { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
            Move on x {}
            Move on y {}
            Move on width {}
            Move on height {}
        }
    }
}
