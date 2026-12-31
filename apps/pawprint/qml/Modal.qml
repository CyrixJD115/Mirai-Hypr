import QtQuick
import "../den"

// What lies over a window until it is answered or left. Tab goes round within it.
Item {
    id: root
    property var win
    property string over: ""
    property string what: ""        // stays while it closes
    property alias item: inside.item
    property real wide: 440
    default property Component panel
    anchors.fill: parent
    onOverChanged: if (over) what = over
    property real a: over ? 1 : 0
    Behavior on a { NumberAnimation { duration: root.over ? Look.opening * 0.7 : Look.opening * 0.35 } }
    visible: a > 0
    function mine(it) { for (let p = it; p; p = p.parent) if (p === root) return true; return false }
    Connections {
        target: root.Window.window
        enabled: root.over !== ""
        function onActiveFocusItemChanged() {
            const from = root.Window.window?.activeFocusItem;
            if (!from || !inside.item || root.mine(from)) return;
            const first = inside.item.nextItemInFocusChain(true);
            if (root.mine(first)) first.forceActiveFocus(Qt.TabFocusReason);
        }
    }
    Rectangle { anchors.fill: parent; color: Look.fade(Look.ink, 0.72 * root.a) }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: root.over = ""; onWheel: {} }
    Frame {
        a: root.a; solid: 0.95
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(20, (parent.height - height) * 0.42)
        width: Math.min(root.wide, parent.width - 40); height: inside.height + 48
        MouseArea { anchors.fill: parent }
        Loader { id: inside; x: 24; y: 24; width: parent.width - 48; active: root.visible; sourceComponent: root.panel }
    }
}
