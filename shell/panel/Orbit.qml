import QtQuick
import Quickshell
import qs.core
import qs.parts

// The emblem at the screen's edge, with the apps on a half circle around it that
// opens away from the edge.
Item {
    id: root
    required property var host
    required property var me // the part with the apps, or one with nothing set
    readonly property alias shape: ring
    readonly property alias apps: shelf
    anchors.fill: parent
    readonly property string edge: host.edge
    readonly property bool open: host.mode === "always" || host.lingering

    AppModel { id: shelf; host: root.host; me: root.me?.id ? root.me : null }
    AppCard { id: popup; host: root.host; apps: shelf }
    StartWindow { id: start; host: root.host }

    // Never larger than the window: with many apps they become smaller.
    readonly property int count: Math.max(1, shelf.entries.length)
    readonly property real most: (host.vertical ? width : height) - host.icon * 0.6 - 14
    readonly property real pitch: Math.min(host.icon + 10, most * Math.PI / count)
    readonly property real size: pitch * host.icon / (host.icon + 10)

    Item {
        id: ring
        readonly property real radius: Math.min(root.most, Math.max(host.icon * 1.6 + 50, root.count * root.pitch / Math.PI))
        readonly property real reach: root.open ? radius + root.size * 0.6 + 8 : 58
        readonly property real along: root.host.vertical ? root.height : root.width
        readonly property real at: { // where along the edge
            const free = radius + root.size, align = root.host.opt("align")
            return Math.max(free, Math.min(along - free, (align === "start" ? free : align === "end" ? along - free : along / 2) + root.host.opt("shift")))
        }
        width: root.host.vertical ? reach : reach * 2
        height: root.host.vertical ? reach * 2 : reach
        x: root.edge === "left" ? 0 : root.edge === "right" ? root.width - width : at - width / 2
        y: root.edge === "top" ? 0 : root.edge === "bottom" ? root.height - height : at - height / 2

        Item {
            id: hub // the middle of the circle, on the screen's edge
            x: root.edge === "left" ? 0 : root.edge === "right" ? parent.width : parent.width / 2
            y: root.edge === "top" ? 0 : root.edge === "bottom" ? parent.height : parent.height / 2
            readonly property real lit: Math.max(0, Math.min(1, grown))
            property real grown: root.open ? 1 : 0
            Behavior on grown { enabled: Theme.slow > 0; NumberAnimation { duration: Theme.slow * 1.8; easing.type: root.open ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.1 } }

            Repeater {
                model: [1, 0.72]
                Rectangle {
                    required property real modelData
                    width: Math.max(0, ring.radius * 2 * modelData * hub.grown); height: width; radius: width / 2
                    x: -width / 2; y: -width / 2
                    color: modelData === 1 ? Qt.alpha(Theme.ink, 0.55 * hub.lit) : "transparent"
                    border { width: 1; color: Qt.alpha(modelData === 1 ? root.host.tone : Theme.steel, 0.5 * hub.lit) }
                }
            }
            Repeater {
                model: ScriptModel { objectProp: "key"; values: shelf.entries }
                AppButton {
                    id: one
                    required property var modelData
                    required property int index
                    host: root.host; apps: shelf; card: popup
                    entry: modelData; free: true; edge: "bottom"
                    property real place: (index + 0.5) / root.count // on the half circle
                    Behavior on place { enabled: hub.grown === 1 && Theme.slow > 0; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                    property real big: hovered ? 1 + Math.min(0.6, root.host.magnify) : 1
                    Behavior on big { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
                    size: root.size * big
                    margin: 5
                    width: size + 10; height: size + 10
                    readonly property real a: Math.PI * (1 - place) - (1 - hub.grown) * 1.2
                    readonly property real out: Math.sin(a) * ring.radius * hub.grown  // away from the edge
                    readonly property real side: Math.cos(a) * ring.radius * hub.grown // along it
                    x: (root.edge === "left" ? out : root.edge === "right" ? -out : side) - width / 2
                    y: (root.edge === "top" ? out : root.edge === "bottom" ? -out : -side) - height / 2
                    z: hovered ? 1 : 0
                    opacity: hub.lit
                    visible: hub.grown > 0.02
                }
            }
            Item {
                width: 72; height: 72
                readonly property real away: 14 - (1 - Math.max(root.host.out, hub.lit)) * 60
                x: -36 + (root.edge === "left" ? away : root.edge === "right" ? -away : 0)
                y: -36 + (root.edge === "top" ? away : root.edge === "bottom" ? -away : 0)
                Rectangle { anchors.fill: parent; radius: 36; color: Theme.ink; border { width: 1; color: Qt.alpha(root.host.tone, 0.6) } }
                HoloIcon {
                    anchors.fill: parent; anchors.margins: 9
                    source: Theme.logo; sourceSize: Qt.size(108, 108); lit: root.open ? 1 : 0
                    rotation: 40 * turning.t % 360
                    Pulse { id: turning; wanted: root.open && root.host.awake }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    onClicked: event => {
                        if (event.button === Qt.RightButton) { const p = mapToItem(null, event.x, event.y), at = root.host.toScreen(p.x, p.y); return Panels.menu(root.host.screenName, at.x, at.y, root.host.pid, root.me?.id ?? "") }
                        popup.close()
                        const part = root.host.me?.parts.find(q => q.kind === "start"), opens = part ? Panels.partOpt(part, "opens") : "menu"
                        if (event.button === Qt.LeftButton && opens === "menu") start.toggle(parent)
                        else Panels.act(event.button === Qt.LeftButton ? opens : "launcher", "", root.host.screenName)
                    }
                }
            }
        }
    }
}
