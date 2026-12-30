import QtQuick
import qs.core
import qs.parts
import qs.panel
import qs.modules.common.widgets

// What can be done with the part under the pointer, right beside it. It slides
// from one to the next.
Item {
    id: root
    required property string screenName
    required property point at
    readonly property var on: Edit.hovered
    readonly property bool mine: on?.screen === screenName && !Panels.drag && !Edit.carried
    property bool shown: false
    property var last: null
    readonly property var part: last ? Panels.part(last.id) : null
    readonly property rect box: last?.box ?? Qt.rect(0, 0, 0, 0)
    readonly property string edge: last?.edge ?? "top"

    // Once out it follows at once. Going over to it takes a moment.
    onOnChanged: follow()
    onMineChanged: follow()
    function follow() {
        const mine = on?.screen === screenName && !Panels.drag && !Edit.carried // the property may be behind
        if (!mine) { come.stop(); away.stop(); shown = false; return }
        if (!shown) come.restart()
        else { last = on; away.restart() }
        away.restart()
    }
    Timer { id: come; interval: 160; onTriggered: if (root.mine) { root.last = root.on; root.shown = true } }
    Timer { id: away; interval: 1600; onTriggered: if (over.hovered || Edit.over === root.last?.id) restart(); else { root.shown = false; if (root.mine) Edit.hovered = null } }
    HoverHandler { id: over; onHoveredChanged: { Edit.barHovered = hovered; if (hovered) away.stop(); else { away.interval = 500; away.restart(); away.interval = 1600 } } }

    readonly property bool tall: edge === "left" || edge === "right"
    width: row.width + 14; height: 42
    x: Math.max(4, Math.min(parent.width - width - 4, tall ? (edge === "left" ? box.x + box.width + 2 : box.x - width - 2) : box.x + box.width / 2 - width / 2))
    y: Math.max(4, Math.min(parent.height - height - 4, tall ? box.y + box.height / 2 - height / 2 : edge === "top" ? box.y + box.height + 2 : box.y - height - 2))
    Behavior on x { enabled: root.shown; NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
    Behavior on y { enabled: root.shown; NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }

    Holo {
        anchors.fill: parent
        shown: root.shown && !!root.part; open: 0
        duration: Math.min(220, Motion.panelMs)
        cut: 9; grid: 0; flat: true
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        Row {
            id: row
            anchors.centerIn: parent
            Item { // the grip: the part goes with it
                objectName: "tool:grip"
                width: name.width + 40; height: 34
                MaterialSymbol { x: 6; anchors.verticalCenter: parent.verticalCenter; text: "drag_indicator"; iconSize: 17; color: grip.containsMouse ? Theme.neon : Theme.dim }
                Label { id: name; x: 26; height: parent.height; text: root.part ? Edit.name(root.part) : ""; color: Theme.fg; font.pixelSize: 12 }
                MouseArea {
                    id: grip
                    anchors.fill: parent
                    hoverEnabled: true; preventStealing: true
                    cursorShape: Panels.drag ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property point from
                    property string id: ""
                    onPressed: e => { from = Qt.point(e.x, e.y); id = "" }
                    onPositionChanged: e => {
                        if (!pressed) return
                        if (!id && Math.hypot(e.x - from.x, e.y - from.y) > 6 && root.part) { id = root.part.id; Panels.grab({ id: id }) }
                        const p = mapToItem(root.parent, e.x, e.y)
                        if (id && Panels.drag) Panels.dragTo(root.at.x + p.x, root.at.y + p.y)
                    }
                    onReleased: if (id && Panels.drag) Panels.land()
                    onCanceled: if (id) Panels.letGo()
                }
            }
            Glyph { objectName: "tool:tune"; symbol: "tune"; size: 18; implicitWidth: 34; implicitHeight: 34; on: Panels.picked === root.last?.id; onClicked: Edit.pick(root.last.id, root.screenName) }
            Glyph { objectName: "tool:copy"; symbol: "content_copy"; size: 18; implicitWidth: 34; implicitHeight: 34; onClicked: Edit.copy(root.last.id) }
            Glyph { objectName: "tool:remove"; symbol: "delete"; size: 18; implicitWidth: 34; implicitHeight: 34; danger: true; onClicked: Edit.drop(root.last.id) }
        }
    }
}
