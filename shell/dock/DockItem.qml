import QtQuick
import qs.parts
import Quickshell
import qs.core
import qs.services as II

// One app in the dock.
Item {
    id: root
    required property var dock
    property var app: null
    property Item track: null
    property bool launcher: false
    property bool free: false // placed by the orbit, not in a row
    property real zoom: 1
    readonly property var windows: app?.toplevels ?? []
    readonly property bool active: launcher ? dock.starting : windows.some(w => w.activated)
    readonly property alias hovered: area.containsMouse
    readonly property var entry: app ? DesktopEntries.byId(app.appId) : null
    opacity: track?.dragged === root ? 0.48 : 1
    Accessible.role: Accessible.Button
    Accessible.name: launcher ? (dock.cfg.startMenu ? "Start" : "Launcher") : entry?.name ?? app?.appId ?? ""
    function cycle(step) {
        if (!windows.length) return
        const index = windows.findIndex(w => w.activated)
        windows[index < 0 ? 0 : (index + step + windows.length) % windows.length].activate()
    }

    readonly property int news: {
        if (!app || !dock.cfg.badges) return 0
        const id = app.appId.toLowerCase().split(".").pop(), name = (entry?.name ?? id).toLowerCase()
        return II.Notifications.list.filter(n => { const a = n.appName.toLowerCase(); return a && (a === name || a === id) }).length
    }

    implicitWidth: dock.size
    implicitHeight: dock.size
    property real shown: zoom
    Behavior on shown { enabled: root.free; NumberAnimation { duration: Theme.fast; easing.type: Easing.OutQuad } }

    Item {
        id: body
        width: root.dock.size * root.shown; height: width
        // Growing away from the edge.
        x: root.free ? (parent.width - width) / 2 : root.dock.side === "right" ? parent.width - width : root.dock.side === "left" ? 0 : (parent.width - width) / 2
        y: root.free ? (parent.height - height) / 2 : root.dock.side === "bottom" ? parent.height - height : (parent.height - height) / 2
        property real hop: 0
        transform: Translate { x: root.dock.side === "left" ? body.hop : root.dock.side === "right" ? -body.hop : 0; y: root.dock.side === "bottom" ? -body.hop : 0 }
        SequentialAnimation {
            id: bounce
            loops: 2
            NumberAnimation { target: body; property: "hop"; to: 18; duration: 190; easing.type: Easing.OutQuad }
            NumberAnimation { target: body; property: "hop"; to: 0; duration: 240; easing.type: Easing.InQuad }
        }

        Rectangle { anchors.fill: parent; radius: width * 0.28; color: Qt.alpha(Theme.neon, root.active ? 0.13 : area.containsMouse ? 0.07 : 0); Behavior on color { ColorAnimation { duration: Theme.fast } } }
        HoloIcon {
            id: icon
            sourceSize: Qt.size(128, 128)
            lit: root.active || area.containsMouse ? 1 : 0
            visible: !root.launcher
            anchors.fill: parent; anchors.margins: parent.width * 0.09
            mipmap: true
            source: root.app ? Quickshell.iconPath(II.AppSearch.guessIcon(root.app.appId), "application-x-executable") : ""
            monochrome: root.dock.cfg.monochromeIcons
        }
        HoloIcon {
            visible: root.launcher
            lit: root.active || area.containsMouse ? 1 : 0
            anchors.fill: parent; anchors.margins: parent.width * 0.06
            source: root.launcher ? Theme.logo : ""
            sourceSize: Qt.size(96, 96); mipmap: true
            rotation: root.active ? 0 : area.containsMouse ? -12 : 0
            Behavior on rotation { NumberAnimation { duration: Theme.slow * 2; easing.type: Easing.OutBack } }
        }
        Rectangle {
            visible: root.news > 0
            anchors { top: parent.top; right: parent.right; margins: -2 }
            width: Math.max(16, count.implicitWidth + 8); height: 16; radius: 8
            color: Theme.rose
            Text { id: count; anchors.centerIn: parent; text: Math.min(99, root.news); color: Theme.ink; font { family: Theme.font; pixelSize: 10; bold: true } }
        }
    }

    // Windows-style progress stroke or individual lights at the outer edge.
    readonly property bool underline: dock.cfg.indicator === "bar" && !free
    Grid {
        visible: root.windows.length > 0
        columns: root.dock.upright && !root.free ? 1 : 4
        spacing: 3
        x: root.free || root.dock.side === "bottom" ? (parent.width - width) / 2 : root.dock.side === "left" ? -width - 3 : parent.width + 3
        y: root.free ? parent.height + 1 : root.dock.side === "bottom" ? parent.height + 3 : (parent.height - height) / 2
        Repeater {
            model: root.underline ? 1 : Math.min(3, root.windows.length)
            Rectangle {
                readonly property real long: root.underline ? root.dock.size * root.shown * (root.active ? 0.68 : 0.28)
                    : root.active && root.windows.length === 1 ? 14 : 4
                width: root.dock.upright && !root.free ? 3 : long; height: root.dock.upright && !root.free ? long : 3; radius: 2
                color: root.active ? Theme.neon : Theme.dim
                Behavior on color { ColorAnimation { duration: Theme.fast } }
            }
        }
    }

    function openNew() {
        if (!entry) { dock.card_(root, true); return }
        II.TaskbarApps.launch(entry)
        if (Settings.o.motion && !Motion.paused) bounce.restart()
    }

    Timer { id: look; interval: 380; onTriggered: root.dock.card_(root, false) }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onContainsMouseChanged: if (containsMouse && root.windows.length > 0 && root.dock.cfg.previews === "hover") look.restart(); else look.stop()
        property bool dragging: false
        property point origin
        onPressed: event => {
            dragging = false
            look.stop()
            origin = mapToItem(root.dock.contentItem, event.x, event.y)
        }
        onPositionChanged: event => {
            if (!(pressedButtons & Qt.LeftButton) || !root.track || !root.app?.pinned) return
            const p = mapToItem(root.dock.contentItem, event.x, event.y)
            if (!dragging && Math.hypot(p.x - origin.x, p.y - origin.y) < Qt.styleHints.startDragDistance) return
            dragging = true
            root.track.drag(root, mapToItem(root.track, event.x, event.y))
        }
        onReleased: if (dragging) root.track.drop(true)
        onCanceled: if (dragging) root.track.drop(false)
        onClicked: event => {
            if (dragging) return
            Sounds.play("press")
            look.stop()
            if (root.launcher) return root.dock.launch(root, event.button)
            if (event.button === Qt.RightButton) return root.dock.card_(root, true)
            root.dock.card_(null, false)
            if (event.button === Qt.MiddleButton || root.windows.length === 0) return root.openNew()
            root.cycle(1)
        }
        onWheel: event => {
            if (root.windows.length < 2) return
            root.cycle(event.angleDelta.y < 0 ? 1 : -1)
        }
    }
}
