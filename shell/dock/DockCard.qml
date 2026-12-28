import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.core
import qs.parts
import qs.services as II

// Live pictures of an app's windows, and on a right click what can be done.
PopupWindow {
    id: root
    required property var dock
    property var item: null
    property bool menu: false
    readonly property var app: item?.app ?? null
    readonly property var windows: app?.toplevels ?? []
    readonly property int pin: app ? II.TaskbarApps.pinIndex(app.appId) : -1
    readonly property bool near: inside.hovered || (item?.hovered ?? false)
    onNearChanged: if (near) leave.stop(); else leave.restart()
    onItemChanged: if (item && !near) leave.restart()
    onWindowsChanged: if (item && windows.length === 0 && !menu) item = null
    Timer { id: leave; interval: 260; onTriggered: root.item = null }

    function move(delta) {
        const id = app.appId
        item = null
        II.TaskbarApps.movePin(id, delta)
    }

    visible: !!item
    color: "transparent"
    anchor {
        item: root.item
        readonly property int away: root.dock.side === "left" ? Edges.Right : root.dock.side === "right" ? Edges.Left : Edges.Top
        edges: away; gravity: away
        adjustment: PopupAdjustment.Slide
    }
    // The dock may still be sliding in, or growing.
    Connections { target: root.dock; enabled: root.visible; function onOutChanged() { root.anchor.updateAnchor() } }
    Connections {
        target: root.item; enabled: root.visible
        function onShownChanged() { root.anchor.updateAnchor() }
        function onXChanged() { root.anchor.updateAnchor() }
        function onYChanged() { root.anchor.updateAnchor() }
    }

    // The gap belongs to the card, so the pointer can cross it.
    readonly property string side: dock.side
    implicitWidth: box.width + (side === "bottom" ? 0 : 20); implicitHeight: box.height + (side === "bottom" ? 20 : 0)
    HoverHandler { id: inside }

    Surface {
        id: box
        radius: 20
        x: root.side === "left" ? 20 : 0
        width: col.width + 24; height: col.height + 22
        open: 0; shown: root.visible; duration: Math.min(270, Motion.panelMs)
        Column {
            id: col
            anchors.centerIn: parent
            spacing: 10
            Label { text: root.item?.entry?.name ?? root.app?.appId ?? ""; color: Theme.fg; font.pixelSize: 12; width: Math.min(implicitWidth, 300) }
            Row {
                spacing: 10
                visible: root.windows.length > 0
                Repeater {
                    model: ScriptModel { values: root.windows.slice(0, 5) }
                    Column {
                        id: one
                        required property var modelData
                        spacing: 6
                        ClippingRectangle {
                            radius: 10
                            color: Theme.ink
                            border { width: 1; color: over.hovered || one.modelData.activated ? Theme.neon : Qt.alpha(Theme.steel, 0.7) }
                            width: Math.max(120, view.implicitWidth); height: Math.max(70, view.implicitHeight)
                            ScreencopyView { id: view; anchors.centerIn: parent; captureSource: root.visible ? one.modelData : null; live: root.visible; constraintSize: Qt.size(220, 132) }
                            HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: { one.modelData.activate(); root.item = null } }
                            TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: one.modelData.close() }
                            Rectangle {
                                visible: over.hovered
                                anchors { top: parent.top; right: parent.right; margins: 5 }
                                width: 22; height: 22; radius: 11; color: Qt.alpha(Theme.ink, 0.85)
                                Label { anchors.centerIn: parent; text: "✕"; color: Theme.rose }
                                TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: one.modelData.close() }
                            }
                        }
                        Label { width: parent.width; text: one.modelData.title; font.pixelSize: 10; track: 0 }
                    }
                }
            }
            Row {
                visible: root.menu
                TextButton { visible: !!root.item?.entry; text: "Open new"; size: 10; onClicked: { root.item.openNew(); root.item = null } }
                TextButton { text: root.pin >= 0 ? "Unpin" : "Pin"; size: 10; onClicked: { II.TaskbarApps.togglePin(root.app.appId); root.item = null } }
                TextButton { visible: root.pin > 0; text: root.dock.upright ? "Up" : "Left"; size: 10; onClicked: root.move(-1) }
                TextButton { visible: root.pin >= 0 && root.pin < II.TaskbarApps.pins.length - 1; text: root.dock.upright ? "Down" : "Right"; size: 10; onClicked: root.move(1) }
                TextButton { visible: root.windows.length > 0; text: root.windows.length > 1 ? "Close all" : "Close"; danger: true; size: 10; onClicked: { root.windows.forEach(w => w.close()); root.item = null } }
            }
        }
    }
}
