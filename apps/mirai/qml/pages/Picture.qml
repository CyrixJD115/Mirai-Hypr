import QtQuick
import ".."

// A picture to press. `on` is the one that is worn or chosen.
Tap {
    id: root
    property alias file: cover.file
    property bool on: false
    /// Shown while it is pointed at: 0 to 1.
    property real near: hovered || busy || activeFocus && root.focusReason !== Qt.MouseFocusReason ? 1 : 0
    property bool busy: false
    property int index: 0
    property real a: 1
    default property alias content: over.data
    opacity: Look.ramp(0, 0.7, a)
    Behavior on near { enabled: Look.motion; NumberAnimation { duration: Look.quick * 1.4; easing.type: Easing.OutCubic } }
    Accessible.checked: on
    // The arrows go on from the one that was pressed.
    onClicked: if (!activeFocus) forceActiveFocus(Qt.MouseFocusReason)
    onActiveFocusChanged: if (activeFocus) GridView.view.currentIndex = index
    Rectangle {
        anchors.fill: parent
        radius: Look.round(16)
        color: "transparent"
        border { width: 2; color: Look.fade(root.on || root.busy || root.activeFocus ? Look.accent : Look.line, root.on || root.busy ? 1 : root.activeFocus ? 0.8 : 0.25 + 0.6 * root.near) }
        Behavior on border.color { ColorAnimation { duration: Look.quick } }
    }
    Cover {
        id: cover
        anchors { fill: parent; margins: 4 }
        radius: Look.round(12)
        zoom: 1 + 0.06 * root.near
    }
    Item { id: over; anchors { fill: parent; margins: 4 } }
}
