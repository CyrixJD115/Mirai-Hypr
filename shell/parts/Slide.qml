import QtQuick
import qs.core

// A thin slider from 0 to 1: drag it, click it, or scroll over it. `moved` says
// where to; keep it yourself. `live` lights the line up to a second value, such
// as what is heard right now.
Item {
    id: root
    property real value: 0
    property real live: -1
    property color tone: Theme.neon
    signal moved(real value)
    property real held: -1
    readonly property real now: Math.max(0, Math.min(1, held >= 0 ? held : value))
    implicitWidth: 160; implicitHeight: 18
    Rectangle { radius: Style.between(0, 1); anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 2; color: Qt.alpha(root.tone, 0.16) }
    Rectangle { radius: Style.between(0, 1); anchors.verticalCenter: parent.verticalCenter; width: parent.width * root.now; height: 2; color: Qt.alpha(root.tone, root.live < 0 ? 0.9 : 0.4) }
    Rectangle { radius: Style.between(0, 1); visible: root.live >= 0; anchors.verticalCenter: parent.verticalCenter; width: parent.width * Math.min(root.now, root.live * root.now); height: 2; color: root.tone }
    Rectangle { x: Math.round((parent.width - width) * root.now); anchors.verticalCenter: parent.verticalCenter; width: 3; height: area.containsMouse || area.pressed ? 14 : 10; color: Theme.amber }
    MouseArea {
        id: area
        anchors { fill: parent; margins: -3 }
        hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
        function to(x) { root.held = Math.max(0, Math.min(1, (x - 3) / root.width)); root.moved(root.held) }
        onPressed: e => to(e.x)
        onPositionChanged: e => { if (pressed) to(e.x) }
        onReleased: root.held = -1
        onCanceled: root.held = -1
        onWheel: e => root.moved(Math.max(0, Math.min(1, root.value + (e.angleDelta.y > 0 ? 0.05 : -0.05))))
    }
}
