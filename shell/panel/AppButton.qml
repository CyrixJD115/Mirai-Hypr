import QtQuick
import Quickshell
import qs.modules.common
import qs.core
import qs.parts
import qs.services as II

// One app or window. It fills its cell, which reaches from the screen's edge to
// beyond the icon, so that a pointer thrown at the edge hits it.
Item {
    id: root
    required property var host
    required property var apps   // the AppModel
    required property var card   // the AppCard they share
    required property var entry  // { key, appId, pinned, windows } or { more: [...] }
    property string edge: host.edge
    property bool free: false    // stands alone, in an orbit
    property real size: 44       // of the icon now
    property real margin: 9      // between the icon and the screen's edge
    property real words: 0       // room for the title
    property real grown: 1       // 0 before it is there
    property bool canDrag: false
    property bool held: false
    signal dragged(point at)
    signal dropped(bool keep)

    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property var more: entry.more ?? null
    readonly property var windows: entry.windows ?? []
    readonly property var app: more ? null : apps.entryOf(entry.appId)
    readonly property bool active: windows.some(w => w.activated)
    readonly property bool urgent: windows.some(w => w.HyprlandToplevel?.urgent)
    readonly property bool away: windows.length > 0 && windows.every(w => II.TaskbarApps.isAway(w))
    readonly property alias hovered: area.containsMouse
    readonly property bool lit: active || hovered || card.button === root
    readonly property int news: more || !apps.opt("badges") ? 0 : II.TaskbarApps.newsOf(entry.appId, app)
    readonly property string title: more ? more.length + " more" : windows.length === 1 ? windows[0].title || apps.nameOf(entry) : apps.nameOf(entry)
    Accessible.role: Accessible.Button
    Accessible.name: title
    Accessible.onPressAction: press()

    // From the click until its window is there.
    property bool starting: false
    onWindowsChanged: if (windows.length > waitingFrom) starting = false
    property int waitingFrom: 0
    Timer { running: root.starting; interval: 9000; onTriggered: root.starting = false }
    function launch() {
        if (!app) { card.show(root, "menu"); return }
        II.TaskbarApps.launch(app)
        waitingFrom = windows.length
        starting = true
    }
    function press() {
        if (more) return card.show(root, "more")
        if (!windows.length) return launch()
        if (windows.length === 1) {
            if (active && apps.opt("minimise")) return II.TaskbarApps.putAway(windows[0])
            return apps.show(windows[0])
        }
        const how = apps.opt("click")
        if (how === "previews") card.show(root, "look")
        else if (how === "overview") Panels.act("overview", "", host.screenName)
        else apps.cycle(windows, 1)
    }

    Rectangle { // light from the screen's edge
        id: beam
        readonly property color hot: Qt.alpha(root.urgent ? Theme.amber : Theme.neon, root.active ? 0.3 : 0.16)
        readonly property bool first: root.edge === "top" || root.edge === "left"
        anchors.fill: icon; anchors.margins: -Math.min(3, root.margin / 2)
        visible: opacity > 0
        opacity: root.lit || root.urgent ? root.grown : 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        radius: Style.between(2, width * 0.25)
        gradient: Gradient {
            orientation: root.vertical ? Gradient.Horizontal : Gradient.Vertical
            GradientStop { position: 0; color: beam.first ? beam.hot : "transparent" }
            GradientStop { position: 1; color: beam.first ? "transparent" : beam.hot }
        }
    }

    // It is written from the edge on, and erased the same way.
    Item {
        id: icon
        readonly property real hop: area.pressed && !root.held ? root.size * 0.05 : 0
        width: root.size; height: root.size
        x: (root.vertical ? (root.free ? (parent.width - width) / 2 : root.edge === "left" ? root.margin : parent.width - width - root.margin) : root.words > 0 ? Math.min(root.margin, (parent.width - root.words - width) / 2) : (parent.width - width) / 2)
        y: root.vertical ? (parent.height - height) / 2 : root.free ? (parent.height - height) / 2 : root.edge === "top" ? root.margin : parent.height - height - root.margin
        scale: 1 - hop / Math.max(1, root.size)
        opacity: root.held ? 0.85 : root.away ? 0.45 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        Item {
            readonly property bool far: root.edge === "bottom" || root.edge === "right"
            clip: root.grown < 1
            visible: root.grown > 0
            width: root.vertical ? parent.width * root.grown : parent.width
            height: root.vertical ? parent.height : parent.height * root.grown
            x: root.vertical && far ? parent.width - width : 0
            y: !root.vertical && far ? parent.height - height : 0
            HoloIcon {
                x: -parent.x + icon.width * 0.05; y: -parent.y + icon.height * 0.05
                width: icon.width * 0.9; height: width
                visible: !root.more
                implicitSize: 64
                lit: root.lit ? 1 : 0
                source: root.more ? "" : Quickshell.iconPath(II.AppSearch.guessIcon(root.entry.appId), "application-x-executable")
                monochrome: apps.opt("mono") === true
            }
            Rectangle {
                visible: !!root.more
                x: -parent.x + icon.width * 0.12; y: -parent.y + icon.height * 0.12
                width: icon.width * 0.76; height: width
                color: Qt.alpha(Theme.neon, root.lit ? 0.16 : 0.05)
                border { width: 1; color: Qt.alpha(Theme.neon, root.lit ? 0.8 : 0.35) }
                Label { anchors.centerIn: parent; text: root.more ? "+" + root.more.length : ""; track: 0; font.pixelSize: Math.max(9, root.size * 0.3); color: Theme.neon }
            }
        }
        Rectangle { // where it is being written
            visible: root.grown > 0 && root.grown < 1
            color: Theme.neon
            readonly property real at: (root.edge === "top" || root.edge === "left" ? root.grown : 1 - root.grown) * root.size
            width: root.vertical ? 2 : parent.width; height: root.vertical ? parent.height : 2
            x: root.vertical ? at - 1 : 0; y: root.vertical ? 0 : at - 1
        }
        Rectangle {
            visible: root.news > 0 && root.grown === 1
            anchors { top: parent.top; right: parent.right; margins: -2 }
            height: Math.max(12, Math.min(18, root.size * 0.36)); width: Math.max(height, count.implicitWidth + 7); radius: Style.between(2, height / 2)
            color: Theme.rose
            Text { id: count; anchors.centerIn: parent; text: Math.min(99, root.news); color: Theme.ink; font { family: Appearance.font.family.numbers; pixelSize: parent.height * 0.62; bold: true; features: Style.letters(Appearance.font.family.numbers, true) } }
        }
    }
    Label {
        visible: root.words > 12
        x: icon.x + icon.width + 6; width: Math.max(0, root.words - 8)
        anchors.verticalCenter: icon.verticalCenter
        text: root.title; track: 0
        font.pixelSize: Math.round(12 * host.textScale)
        color: root.active ? Theme.fg : Theme.dim
        opacity: root.grown
    }

    // Open windows: a stroke or a light each, at the screen's edge.
    readonly property string mark: apps.opt("mark") ?? "bar"
    Grid {
        id: marks
        readonly property real thin: Math.max(2, Math.min(3, root.margin * 0.4))
        readonly property real off: Math.max(1, (root.margin - thin) / 2)
        visible: !root.more && (root.windows.length > 0 || root.starting) && (root.mark !== "none" || root.starting)
        opacity: root.grown
        columns: root.vertical ? 1 : 4
        spacing: 3
        x: !root.vertical ? icon.x + (icon.width - width) / 2 : root.edge === "left" ? off : parent.width - width - off
        y: root.vertical ? icon.y + (icon.height - height) / 2 : root.free ? icon.y + icon.height + 2 : root.edge === "top" ? off : parent.height - height - off
        Repeater {
            model: root.mark !== "dots" || root.starting ? 1 : Math.min(3, root.windows.length)
            Rectangle {
                id: stroke
                property real long: root.mark !== "dots" || root.starting ? root.size * (root.starting ? 0.7 : root.active ? 0.68 : root.windows.length > 1 ? 0.4 : 0.24)
                    : root.active && root.windows.length === 1 ? 14 : 4
                Behavior on long { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                width: root.vertical ? marks.thin : long; height: root.vertical ? long : marks.thin
                radius: Style.between(0, 2)
                color: root.starting ? Qt.alpha(Theme.neon, 0.25) : root.urgent ? Theme.amber : root.active ? Theme.neon : Theme.dim
                Behavior on color { ColorAnimation { duration: Theme.fast } }
                Rectangle { // runs until the window is there
                    visible: root.starting
                    readonly property real at: (Math.sin(run.t * 4) + 1) / 2 * (stroke.long - 8)
                    width: root.vertical ? parent.width : 8; height: root.vertical ? 8 : parent.height
                    x: root.vertical ? 0 : at; y: root.vertical ? at : 0
                    color: Theme.amber
                }
            }
        }
    }
    Pulse { id: run; wanted: root.starting }

    Timer { id: look; interval: apps.opt("wait") ?? 380; onTriggered: root.card.show(root, "look") }
    MouseArea {
        id: area
        anchors.fill: parent
        enabled: root.grown > 0.5
        hoverEnabled: true; preventStealing: true
        cursorShape: root.held ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        property point from
        property bool moved: false
        onContainsMouseChanged: {
            if (containsMouse && !root.held && root.windows.length > 0 && apps.opt("previews") === "hover") look.restart()
            else look.stop()
            if (containsMouse) root.card.over(root)
        }
        onPressed: e => { look.stop(); moved = false; from = mapToItem(host.contentItem, e.x, e.y) }
        onPositionChanged: e => {
            if (!(pressedButtons & Qt.LeftButton) || !root.canDrag) return
            const now = mapToItem(host.contentItem, e.x, e.y)
            if (!moved && Math.hypot(now.x - from.x, now.y - from.y) < Qt.styleHints.startDragDistance) return
            moved = true
            root.card.close()
            root.dragged(now)
        }
        onReleased: if (moved) root.dropped(true)
        onCanceled: if (moved) { moved = false; root.dropped(false) }
        onClicked: e => {
            if (moved) return
            Sounds.play("press")
            look.stop()
            if (e.button === Qt.RightButton) return root.card.show(root, root.more ? "more" : "menu")
            if (e.button === Qt.LeftButton) { if (apps.opt("click") !== "previews" && !root.more) root.card.close(); return root.press() }
            root.card.close()
            const how = apps.opt("middleApp")
            if (root.more || how === "none") return
            if (how === "close") root.windows.forEach(w => w.close())
            else root.launch()
        }
        property real turned: 0
        onWheel: e => {
            if (!apps.opt("wheelApp") || root.windows.length < 2) { e.accepted = false; return }
            turned += e.angleDelta.y || e.angleDelta.x // a touchpad sends many small ones
            if (Math.abs(turned) < 120) return
            apps.cycle(root.windows, turned < 0 ? 1 : -1)
            turned = 0
        }
    }
}
