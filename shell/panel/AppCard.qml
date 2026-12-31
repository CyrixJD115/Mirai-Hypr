pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import qs.core
import qs.parts
import qs.menu
import qs.services as II

// Live pictures of an app's windows, on a right click also what can be done,
// and for the last entry of a full strip the apps that found no room.
PopupWindow {
    id: root
    required property var host
    required property var apps
    property var button: null   // whose card it is; null: closing
    property string how: "look" // look, menu, more
    property var entry: null    // stays while it closes
    property string name: ""
    property var rows: []
    property var above: null    // the rows one level up
    readonly property bool menu: how !== "look"
    readonly property var windows: how === "more" ? [] : (button ? button.windows : entry?.windows) ?? []

    function show(to, what) {
        if (what === "look" && (apps.held || (button && menu))) return
        leave.stop()
        how = what
        entry = to.entry
        name = what === "more" ? "More apps" : apps.nameOf(entry)
        above = null
        rows = what === "menu" ? apps.rows(entry, () => to.launch()) : what === "more" ? hiddenRows() : []
        button = to
    }
    function hiddenRows() {
        return entry.more.map(e => ({ label: e.windows.length === 1 ? e.windows[0].title || apps.nameOf(e) : apps.nameOf(e), glyph: e.windows.length ? "web_asset" : "apps",
            checked: e.windows.some(w => w.activated), run: () => {
                if (e.windows.length) apps.cycle(e.windows, 1)
                else { const app = apps.entryOf(e.appId); if (app) II.TaskbarApps.launch(app) }
            } }))
    }
    function close() { button = null }
    /// The pointer came over another one: a card that is open moves there.
    function over(to) { if (button && !menu && button !== to) { if (to.windows.length) show(to, "look"); else close() } }
    readonly property bool near: inside.hovered || (button?.hovered ?? false)
    onNearChanged: if (near) leave.stop(); else if (!menu) leave.restart()
    onButtonChanged: {
        host.hold(root, !!button)
        if (button && !near && !menu) leave.restart()
    }
    onWindowsChanged: if (button && !menu && windows.length === 0) close()
    Component.onDestruction: host.hold(root, false)
    Timer { id: leave; interval: 260; onTriggered: if (!root.menu) root.close() }

    visible: !!button || !box.gone
    color: "transparent"
    // A menu goes when one clicks elsewhere. The compositor must know the popup first.
    Timer { id: settling; interval: 80; running: !!root.button && root.menu }
    HyprlandFocusGrab { windows: [root]; active: !!root.button && root.menu && !settling.running; onCleared: if (root.menu) root.close() }

    property Item last: null
    Binding on last { when: !!root.button; value: root.button; restoreMode: Binding.RestoreNone }
    anchor {
        item: root.last
        edges: root.host.away; gravity: root.host.away
        adjustment: PopupAdjustment.Slide
    }
    // The panel may still be sliding in, or the icon growing.
    function follow() { if (visible) anchor.updateAnchor() }
    Connections { target: root.host; function onOutChanged() { root.follow() } }
    Connections {
        target: root.button
        function onXChanged() { root.follow() }
        function onYChanged() { root.follow() }
        function onSizeChanged() { root.follow() }
        function onDestroyed() { root.close() }
        ignoreUnknownSignals: true
    }

    // The gap belongs to the card, so the pointer can cross it.
    readonly property int gap: 14
    readonly property string edge: host.edge
    implicitWidth: box.width + (host.vertical ? gap : 0)
    implicitHeight: box.height + (host.vertical ? 0 : gap)
    HoverHandler { id: inside }

    Surface {
        id: box
        radius: 20
        x: root.edge === "left" ? root.gap : 0
        y: root.edge === "top" ? root.gap : 0
        width: Math.max(root.menu ? 252 : 120, col.width + 24); height: col.height + 22
        open: 0; shown: !!root.button; duration: Math.min(270, Motion.panelMs)
        flat: !root.host.vertical
        sound: root.menu ? "menu" : ""
        Column {
            id: col
            x: 12; y: 11
            spacing: 10
            Item {
                width: Math.max(title.implicitWidth, root.menu ? 228 : 0); height: 18
                Label { id: title; anchors.verticalCenter: parent.verticalCenter; text: root.name; color: Theme.fg; font.pixelSize: 12; width: Math.min(implicitWidth, 300) }
                Label { anchors { right: parent.right; verticalCenter: parent.verticalCenter } visible: root.menu && root.windows.length > 1; text: root.windows.length; color: Theme.neon }
            }
            Grid {
                id: pictures
                readonly property int most: root.host.vertical ? 1 : 4
                readonly property size room: root.windows.length > 3 || root.menu ? Qt.size(150, 92) : Qt.size(220, 132)
                spacing: 10
                visible: root.windows.length > 0
                columns: root.menu ? Math.min(2, root.windows.length) : most
                Repeater {
                    model: ScriptModel { values: root.windows.slice(0, root.menu ? 4 : 8) }
                    Column {
                        id: one
                        required property var modelData
                        spacing: 6
                        ClippingRectangle {
                            radius: Style.between(0, 10)
                            color: Theme.ink
                            border { width: 1; color: over.hovered || one.modelData.activated ? Theme.neon : Qt.alpha(Theme.steel, 0.7) }
                            width: root.menu ? (root.windows.length > 1 ? 109 : 228) : Math.max(120, view.implicitWidth)
                            height: Math.max(root.menu ? 60 : 70, Math.min(view.implicitHeight, pictures.room.height))
                            ScreencopyView { id: view; anchors.centerIn: parent; captureSource: root.visible ? one.modelData : null; live: root.visible && !Motion.paused; constraintSize: pictures.room }
                            Label { anchors.centerIn: parent; visible: !view.hasContent; text: II.TaskbarApps.isAway(one.modelData) ? "Hidden" : "" }
                            HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: { root.apps.show(one.modelData); root.close() } }
                            TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: one.modelData.close() }
                            Rectangle {
                                radius: Style.between(0, 8)
                                visible: over.hovered
                                anchors { top: parent.top; right: parent.right; margins: 5 }
                                width: 22; height: 22; color: Qt.alpha(Theme.ink, 0.85); border { width: 1; color: Qt.alpha(Theme.rose, 0.6) }
                                Label { anchors.centerIn: parent; text: "✕"; color: Theme.rose }
                                TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: one.modelData.close() }
                            }
                        }
                        Label { width: parent.width; text: one.modelData.title; font.pixelSize: 10; track: 0 }
                    }
                }
            }
            Flickable {
                visible: root.menu
                width: 236; height: root.menu ? Math.min(list.height, Math.max(120, root.host.screen.height * 0.6)) : 0
                x: -4
                contentHeight: list.height; clip: true
                Rows {
                    id: list
                    rows: root.rows
                    onPick: row => {
                        if (row.sub) { root.above = root.rows; root.rows = [{ label: row.label, glyph: "arrow_back", back: true }, { line: true }, ...row.sub]; return }
                        if (row.back) { root.rows = root.above; root.above = null; return }
                        root.close()
                        if (row.run) row.run()
                    }
                }
            }
        }
    }
}
