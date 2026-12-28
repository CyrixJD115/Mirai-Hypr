import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.core
import qs.parts
import qs.services as II
import qs.modules.common

// The dock, on any side, as a floating strip, a full-width panel, bare icons,
// or an orbit that opens around the theme emblem.
Variants {
    model: Config.options.dock.screens === "main" ? [Quickshell.screens[0]] : Quickshell.screens

    PanelWindow {
        id: root
        required property var modelData
        readonly property var cfg: Config.options.dock
        readonly property string side: ["left", "right"].includes(cfg.side) ? cfg.side : "bottom"
        readonly property bool upright: side !== "bottom"
        readonly property bool orbit: cfg.design === "orbit"
        readonly property var apps: II.TaskbarApps.apps
        readonly property var meters: ["Cpu", "Ram", "Gpu", "Temp", "Fan", "Disk", "Battery"]
            .filter(name => cfg["meter" + name]).map(name => name.toLowerCase())
        readonly property real pad: 9
        // Reserve room for the maximum wave and up to three separators. A
        // long list of windows then fits even on a short vertical edge.
        readonly property real capacity: Math.max(1, (upright ? height : width) - pad * 2 - 4)
        readonly property int count: (cfg.launcher ? 1 : 0) + apps.length + meters.length
        readonly property real pitch: orbit ? cfg.size + 10 :
            Math.min(cfg.size + 10, capacity / (Math.max(1, count) + 0.9 + 2.56 * cfg.magnify))
        readonly property real size: pitch * cfg.size / (cfg.size + 10)
        readonly property real startOffset: orbit ? 54 : strip.thick + strip.edge
        readonly property bool starting: start.open
        readonly property bool tracking: (hover.hovered || !!card.item) && !starting

        readonly property bool bare: (Hyprland.monitorFor(modelData)?.activeWorkspace?.toplevels.values.length ?? 0) === 0
        property bool lingering: false
        readonly property bool wanted: hover.hovered || !!card.item || starting || !!strip.dragged
        onWantedChanged: {  if (wanted) { linger.stop(); lingering = true } else linger.restart() }
        Timer { id: linger; interval: 320; onTriggered: root.lingering = false }
        readonly property bool shown: cfg.hide === "never" || lingering || (cfg.hide === "windows" && bare)
        property real out: shown ? 1 : 0 // 0 is beyond the edge
        Behavior on out { NumberAnimation { duration: Theme.slow * 1.4; easing.type: root.shown ? Easing.OutBack : Easing.InCubic; easing.overshoot: 0.9 } }

        screen: modelData
        visible: !GlobalStates.screenLocked && (orbit || count > 0)
        color: "transparent"
        anchors { bottom: true; left: side !== "right"; right: side !== "left"; top: upright }
        exclusionMode: cfg.hide === "never" ? ExclusionMode.Normal : ExclusionMode.Ignore
        exclusiveZone: cfg.hide === "never" ? (orbit ? 64 : size + pad * 2 + (cfg.design === "floating" ? 10 : 0)) : 0
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "furarchy-dock"
        implicitWidth: orbit ? ring.radius + size * 1.6 + 40 : cfg.size * (1 + cfg.magnify) + 60
        implicitHeight: implicitWidth
        mask: Region {
            item: trigger
            regions: !root.orbit && root.shown && strip.strength > 0 ? strip.hits : []
        }

        function card_(item, menu) {
            if ((starting || strip.dragged) && item) return
            card.menu = menu
            card.item = item
        }
        function launch(item, button) {
            card_(null, false)
            if (button === Qt.RightButton) Quickshell.execDetached(["den", "open", "Dock"])
            else if (button === Qt.MiddleButton || !cfg.startMenu) Ui.toggleLauncher(modelData.name)
            else start.toggle(item)
        }
        onSideChanged: if (start) start.open = false
        onVisibleChanged: if (!visible) { start.open = false; card.item = null }

        // The window is the stable coordinate frame. A sibling behind the
        // buttons loses hover as soon as the pointer crosses a MouseArea.
        HoverHandler { id: hover; blocking: false }
        Item {
            id: trigger
            readonly property Item shape: root.orbit ? ring : strip
            readonly property real depth: root.shown ? (root.upright ? shape.width : shape.height) + 14 : 3
            readonly property real length: root.orbit && !root.shown ? 180 : root.upright ? shape.height : shape.width
            width: root.upright ? depth : length
            height: root.upright ? length : depth
            x: root.side === "left" ? 0 : root.side === "right" ? root.width - width : root.orbit ? (root.width - width) / 2 : shape.x
            y: !root.upright ? root.height - height : root.orbit ? (root.height - height) / 2 : shape.y
        }

        DockStrip {
            id: strip
            dock: root
            tracking: root.tracking && !root.orbit
            pointer: root.upright ? hover.point.position.y - root.height / 2 : hover.point.position.x - root.width / 2
        }

        // The fox at the edge, with the apps on a half circle around it.
        Item {
            id: ring
            visible: root.orbit
            readonly property real radius: Math.max(120, root.apps.length * root.pitch / Math.PI)
            readonly property bool open: root.lingering || root.cfg.hide === "never"
            readonly property real reach: open ? radius + root.size : 58
            width: root.upright ? reach : reach * 2
            height: root.upright ? reach * 2 : reach
            x: root.side === "left" ? 0 : root.side === "right" ? root.width - width : (root.width - width) / 2
            y: root.side === "bottom" ? root.height - height : (root.height - height) / 2

            Item {
                id: hub // the middle of the circle, on the screen's edge
                x: root.side === "left" ? 0 : root.side === "right" ? parent.width : parent.width / 2
                y: root.side === "bottom" ? parent.height : parent.height / 2
                readonly property real turn: root.side === "left" ? -Math.PI / 2 : root.side === "right" ? Math.PI / 2 : 0
                readonly property real lit: Math.max(0, Math.min(1, grown))
                property real grown: ring.open ? 1 : 0
                Behavior on grown { NumberAnimation { duration: Theme.slow * 1.8; easing.type: ring.open ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.3 } }

                Repeater {
                    model: [1, 0.72]
                    Rectangle {
                        required property real modelData
                        width: Math.max(0, ring.radius * 2 * modelData * hub.grown); height: width; radius: width / 2
                        x: -width / 2; y: -width / 2
                        color: modelData === 1 ? Qt.alpha(Theme.ink, 0.55 * hub.lit) : "transparent"
                        border { width: 1; color: Qt.alpha(modelData === 1 ? Theme.neon : Theme.steel, 0.5 * hub.lit) }
                    }
                }
                Repeater {
                    model: ScriptModel { objectProp: "appId"; values: root.apps }
                    DockItem {
                        required property var modelData
                        required property int index
                        dock: root; app: modelData; free: true
                        readonly property real a: Math.PI * (1 - (index + 0.5) / Math.max(1, root.apps.length)) - (1 - hub.grown) * 1.2
                        readonly property real r: ring.radius * hub.grown
                        // Turned so that the circle opens away from the edge.
                        readonly property real px: Math.cos(a) * r
                        readonly property real py: -Math.sin(a) * r
                        x: px * Math.cos(-hub.turn) - py * Math.sin(-hub.turn) - width / 2
                        y: px * Math.sin(-hub.turn) + py * Math.cos(-hub.turn) - height / 2
                        opacity: Math.max(0, hub.grown)
                        visible: hub.grown > 0.02
                        zoom: hovered ? 1 + root.cfg.magnify : 1
                    }
                }
                Item {
                    width: 72; height: 72
                    readonly property real away: 14 + (1 - Math.max(root.out, ring.open ? 1 : 0)) * 40
                    x: -36 + (root.side === "left" ? away : root.side === "right" ? -away : 0)
                    y: -36 - (root.side === "bottom" ? away : 0)
                    Rectangle { anchors.fill: parent; radius: 36; color: Theme.ink; border { width: 1; color: Qt.alpha(Theme.neon, 0.6) } }
                    HoloIcon {
                        anchors.fill: parent; anchors.margins: 9
                        source: Theme.logo; sourceSize: Qt.size(108, 108); lit: ring.open ? 1 : 0
                        rotation: 40 * turning.t % 360
                        Pulse { id: turning; wanted: ring.open }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        onClicked: event => root.launch(parent, event.button)
                    }
                }
            }
        }

        DockCard { id: card; dock: root }
        DockStart { id: start; dock: root }
    }
}
