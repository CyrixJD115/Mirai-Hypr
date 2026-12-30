import QtQuick
import Quickshell
import qs
import qs.core
import qs.panel
import qs.menu
import qs.parts as Mirai

// Details of a part: they unfold from the panel's inner edge, whichever side of
// the screen it is on, and the panel stays out as long as they are there.
Item {
    id: root
    required property Item target
    property var host: Panels.hostOf(target)
    property bool wanted: false
    property bool reachable: true // the pointer may go into it
    property color tone: Theme.neon
    property real margin: 14
    property int wait: 160
    default property Component content
    readonly property var window: popup.item
    readonly property bool over: popup.item?.over ?? false
    readonly property bool barred: Panels.editing || Menus.rows.length > 0 || GlobalStates.screenLocked || !target?.visible
    readonly property bool asked: !barred && (wanted || (reachable && open && over))
    property bool open: false
    property bool gone: true
    visible: false
    onAskedChanged: if (asked) { leave.stop(); if (!open) come.restart() } else { come.stop(); if (barred) open = false; else leave.restart() }
    onOpenChanged: { if (open) gone = false; host?.hold(root, open) }
    Component.onDestruction: host?.hold(root, false)
    Timer { id: come; interval: root.wait; onTriggered: root.open = true }
    Timer { id: leave; interval: 180; onTriggered: root.open = false }

    LazyLoader {
        id: popup
        active: !root.gone && !!root.host
        PopupWindow {
            id: window
            readonly property bool over: inside.hovered
            readonly property string edge: root.host.edge
            readonly property bool vertical: root.host.vertical
            readonly property int gap: 8
            visible: true
            color: "transparent"
            implicitWidth: Math.max(1, box.width + gap * 2)
            implicitHeight: Math.max(1, box.height + gap * 2)
            // From the whole depth of the panel, so that it never lies over it.
            function place() {
                const at = root.target.mapToItem(null, 0, 0), deep = root.host.depth
                const wide = root.host.width, tall = root.host.height
                anchor.rect = vertical ? Qt.rect(edge === "left" ? 0 : wide - deep, at.y, deep, Math.max(1, root.target.height))
                    : Qt.rect(at.x, edge === "top" ? 0 : tall - deep, Math.max(1, root.target.width), deep)
                anchor.updateAnchor()
            }
            anchor {
                window: root.host
                edges: root.host.away; gravity: root.host.away
                adjustment: PopupAdjustment.Slide
            }
            Component.onCompleted: place()
            Connections { target: root.host; function onOutChanged() { window.place() } function onDepthChanged() { window.place() } }
            HoverHandler { id: inside }
            Mirai.Holo {
                id: box
                x: window.gap; y: window.gap
                width: (body.item?.implicitWidth ?? 0) + root.margin * 2
                height: (body.item?.implicitHeight ?? 0) + root.margin * 2
                open: 0; shown: root.open
                flat: !window.vertical
                tone: root.tone; cut: 12; radius: 16
                duration: Math.min(300, Motion.panelMs)
                onClosed: if (!root.open) root.gone = true
                Loader { id: body; x: root.margin; y: root.margin; sourceComponent: root.content }
            }
        }
    }
}
