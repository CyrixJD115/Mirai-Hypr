import QtQuick
import qs.core
import qs.panel
import qs.modules.common.widgets

// Over one part while the panels are edited: takes the pointer from it, so that
// it can be picked, dragged and put away.
Item {
    id: root
    required property var host
    required property var me
    required property var slot
    anchors.fill: parent
    z: 5
    readonly property var about: Panels.kind(me?.kind ?? "")
    readonly property bool held: Panels.drag?.id === me?.id
    readonly property bool picked: Panels.picked === me?.id
    readonly property bool over: grip.containsMouse || (Edit.barHovered && Edit.hovered?.id === me?.id)
    readonly property color tone: picked ? Theme.amber : Theme.neon

    // One without a size keeps a place to be taken by.
    Item {
        id: body
        readonly property var host: root.host
        anchors.centerIn: parent
        width: Math.max(parent.width - (root.host.vertical ? 8 : 2), 22)
        height: Math.max(parent.height - (root.host.vertical ? 2 : 8), 22)
        opacity: root.held ? 0.35 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        Rectangle {
            radius: Style.between(0, 9)
            anchors.fill: parent
            color: Qt.alpha(root.tone, root.over || root.held ? 0.18 : root.picked ? (Edit.lifted ? 0.32 : 0.12) : 0.05)
            border { width: 1; color: Qt.alpha(root.tone, root.picked || root.over || root.held ? 0.9 : 0.32) }
            Behavior on color { ColorAnimation { duration: Theme.fast } }
            Behavior on border.color { ColorAnimation { duration: Theme.fast } }
        }
        Repeater { // corners, as on everything that is edited
            model: 4
            Item {
                required property int index
                x: index % 2 ? body.width : 0; y: index > 1 ? body.height : 0
                property real reach: root.picked ? (Edit.lifted ? 14 : 9) : root.over ? 6 : 0
                Behavior on reach { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
                Rectangle { x: parent.index % 2 ? -width : 0; y: parent.index > 1 ? -height : 0; width: parent.reach; height: 2; color: root.tone }
                Rectangle { x: parent.index % 2 ? -width : 0; y: parent.index > 1 ? -height : 0; width: 2; height: parent.reach; color: root.tone }
            }
        }
        MaterialSymbol {
            anchors.centerIn: parent
            // Spaces, and what has nothing to show right now.
            visible: root.me?.kind === "space" || root.width < 14 || root.height < 14
            text: root.about?.symbol ?? "extension"; iconSize: 16; color: root.over ? root.tone : Theme.dim
        }
    }

    Component.onCompleted: { Edit.handles = [...Edit.handles, body]; if (leads) told.restart() }
    Component.onDestruction: { if (Edit.over === me?.id) Edit.over = ""; Edit.handles = Edit.handles.filter(h => h !== body) }
    function box() {
        const p = Edit.desk(host, body, 0, 0)
        return Qt.rect(p.x - host.screen.x, p.y - host.screen.y, body.width, body.height)
    }
    function point() { Edit.hovered = { id: me.id, screen: host.screenName, edge: host.edge, box: box() } }

    // The settings open beside it.
    readonly property bool leads: picked && Panels.editScreen === host.screenName
    onLeadsChanged: if (leads) told.restart()
    // Not while it is still growing, or on its way to its place.
    readonly property real place: slot.rest + slot.size / 2
    onPlaceChanged: if (leads) told.restart()
    Timer { id: told; interval: 60; onTriggered: { const b = root.box(); Edit.spot = { id: root.me.id, x: b.x + b.width / 2, y: b.y + b.height / 2 } } }

    MouseArea {
        id: grip
        anchors.fill: body
        hoverEnabled: true; preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        cursorShape: root.held ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property point from
        property bool gone: false // dragged, and may have been let go with Esc
        onEntered: { Sounds.play("hover"); Edit.over = root.me.id; if (!Panels.drag) root.point() }
        onExited: if (Edit.over === root.me.id) Edit.over = ""
        onPressed: e => { from = Qt.point(e.x, e.y); gone = false }
        onPositionChanged: e => {
            if (!(pressedButtons & Qt.LeftButton)) return
            if (!root.held) {
                if (gone || Panels.drag || Math.hypot(e.x - from.x, e.y - from.y) <= 6) return
                gone = true
                Edit.hovered = null
                Panels.grab({ id: root.me.id })
            }
            const p = Edit.desk(root.host, grip, e.x, e.y)
            Panels.dragTo(p.x, p.y)
        }
        onReleased: e => { if (e.button === Qt.LeftButton && root.held) Panels.land() }
        onCanceled: if (root.held) Panels.letGo()
        onClicked: e => {
            const id = root.me.id, screen = root.host.screenName
            // Later: this may take away the very part that was clicked.
            if (e.button === Qt.MiddleButton) Qt.callLater(Edit.drop, id)
            else if (e.button === Qt.RightButton) {
                const p = Edit.desk(root.host, grip, e.x, e.y)
                Panels.menu(screen, p.x - root.host.screen.x, p.y - root.host.screen.y, root.host.pid, id)
            } else if (!gone) { Sounds.play("press"); Edit.pick(root.picked ? "" : id, screen) }
        }
    }
}
