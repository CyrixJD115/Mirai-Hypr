import QtQuick
import Quickshell
import qs.core
import qs.panel

// Over a whole panel while it is edited: which one it is, and its free places to
// take it by. It lies above the parts, and leaves their handles alone.
Item {
    id: root
    required property var host
    anchors.fill: parent
    readonly property string key: host.pid + "@" + host.screenName
    readonly property bool chosen: Panels.editPanel === host.pid
    readonly property bool here: chosen && Panels.editScreen === host.screenName
    readonly property bool carriedNow: Edit.carried?.panel === host.pid
    /// Its place on the screen.
    readonly property rect box: {
        const o = host.toScreen(0, 0), t = host.trunk
        return Qt.rect(o.x + t.x, o.y + t.y, t.width, t.height)
    }
    property string known: ""
    function enlist() { if (known !== key) { Edit.leave(known, root); known = key } Edit.enlist(key, root) }
    onKeyChanged: enlist()
    Component.onCompleted: enlist()
    Component.onDestruction: Edit.leave(known, root)

    Rectangle {
        radius: Style.between(0, 14)
        x: root.host.trunk.x; y: root.host.trunk.y; width: root.host.trunk.width; height: root.host.trunk.height
        color: Qt.alpha(Theme.amber, free.containsMouse || root.carriedNow ? 0.05 : 0)
        border { width: 1; color: Qt.alpha(root.here ? Theme.amber : Theme.neon, root.here ? 0.75 : root.chosen ? 0.45 : free.containsMouse ? 0.6 : 0.2) }
        opacity: 0
        Component.onCompleted: opacity = 1
        Behavior on opacity { NumberAnimation { duration: Theme.slow } }
        Behavior on color { ColorAnimation { duration: Theme.fast } }
        Behavior on border.color { ColorAnimation { duration: Theme.fast } }
    }
    MouseArea {
        id: free
        x: root.host.trunk.x; y: root.host.trunk.y; width: root.host.trunk.width; height: root.host.trunk.height
        containmentMask: QtObject {
            function contains(p: point): bool { return p.x >= 0 && p.y >= 0 && p.x < free.width && p.y < free.height && !Edit.handleAt(root.host, free, p) }
        }
        hoverEnabled: true; preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: root.carriedNow ? Qt.ClosedHandCursor : root.here ? Qt.SizeAllCursor : Qt.PointingHandCursor
        property point from
        property bool moved: false
        onPressed: e => { from = Qt.point(e.x, e.y); moved = false }
        onPositionChanged: e => {
            if (!(pressedButtons & Qt.LeftButton)) return
            if (!moved && Math.hypot(e.x - from.x, e.y - from.y) <= 12) return
            if (moved && !Edit.carried) return // Esc
            moved = true
            const p = Edit.desk(root.host, free, e.x, e.y)
            Edit.carry(root.host, p.x, p.y)
        }
        // Later: a new edge makes this window anew.
        onReleased: if (moved) Qt.callLater(Edit.settle)
        onCanceled: Edit.carried = null
        onClicked: e => {
            if (moved) return
            if (e.button === Qt.RightButton) {
                const p = Edit.desk(root.host, free, e.x, e.y)
                return Panels.menu(root.host.screenName, p.x - root.host.screen.x, p.y - root.host.screen.y, root.host.pid, "")
            }
            Sounds.play("press")
            Panels.picked = ""
            Edit.choose(root.host.pid, root.host.screenName)
        }
    }
}
