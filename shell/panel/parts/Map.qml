import QtQuick
import Quickshell
import qs.core
import qs.parts as Mirai
import qs.services

// The workspaces to scale: every window is where it is, and as large.
BitPart {
    id: root
    ownInput: true
    readonly property real across: Math.max(14, host.thick - (host.thick >= 32 ? 10 : 4))
    readonly property real gap: host.thick >= 32 ? 5 : 3
    readonly property real avail: Math.min(room, opt("width"))
    property var held: null
    property point point: Qt.point(0, 0)

    /// The screens in the order they stand, in the pixels windows are counted in.
    readonly property var screens: JSON.parse(standing)
    readonly property string standing: JSON.stringify(HyprlandData.monitors.filter(m => opt("screens") === "all" || m.name === host.screenName).map(m => {
        const turned = m.transform % 2 === 1, w = m.width / m.scale, h = m.height / m.scale;
        return { id: m.id, name: m.name, x: m.x, y: m.y, w: turned ? h : w, h: turned ? w : h };
    }).sort((a, b) => a.x - b.x || a.y - b.y))
    // As words, so that asking again and hearing the same draws nothing.
    readonly property string places: JSON.stringify(HyprlandData.workspaces.map(w => [w.id, w.monitor]))
    wanted: screens.length > 0
    function shape(t) { return vertical ? Math.min(across * 2, across * t.screen.h / t.screen.w) : Math.min(across * 4, across * t.screen.w / t.screen.h) }
    /// The tiles as they would be with all the room: { tiles, sum, fixed }. It has to
    /// stand without `room`, as others get theirs from it.
    readonly property var natural: {
        const taken = {}, tiles = [], least = opt("least");
        for (const [id, screen] of JSON.parse(places)) taken[id] = screen;
        for (const s of screens) {
            const ids = Object.keys(taken).map(Number).filter(id => taken[id] === s.name), open = ViewPlaces.openOn(s.name);
            if (open > 0 && !ids.includes(open)) ids.push(open);
            if (s.name === host.screenName) for (let i = 1; i <= least; i++) if (!ids.includes(i) && !(i in taken)) ids.push(i);
            ids.sort((a, b) => a - b).forEach((id, i) => tiles.push({ key: "t" + id, id: id, screen: s, first: i === 0 }));
        }
        if (held) { const id = ViewPlaces.fresh(); if (!tiles.some(t => t.id === id)) tiles.push({ key: "t" + id, id: id, screen: screens.find(s => s.name === host.screenName) ?? screens[0] }) }
        let sum = 0, fixed = -gap;
        for (const t of tiles) { sum += shape(t); fixed += gap + (t.first && t !== tiles[0] ? gap * 2 : 0) }
        return { tiles: tiles, sum: sum, fixed: fixed };
    }
    /// { tiles: [{ key, id, screen, from, size, tall }], length }
    readonly property var plan: {
        const sum = natural.sum, fixed = natural.fixed, tiles = natural.tiles.map(t => Object.assign({}, t));
        const k = sum > 0 ? Math.max(0.55, Math.min(1, (avail - fixed) / sum)) : 1;
        let x = 0;
        for (const t of tiles) {
            if (t.first && t !== tiles[0]) x += gap * 2;
            t.from = x; t.size = shape(t) * k;
            t.tall = vertical ? t.size * t.screen.w / t.screen.h : t.size * t.screen.h / t.screen.w;
            x += t.size + gap;
        }
        return { tiles: tiles, length: Math.max(0, x - gap) };
    }
    /// What it would take if nothing else wanted room. It says so without looking at `room`.
    readonly property real ideal: Math.min(opt("width"), Math.ceil(Math.max(0, natural.sum + natural.fixed)))
    readonly property real long: Math.ceil(Math.min(avail, plan.length))
    implicitWidth: vertical ? host.thick : long
    implicitHeight: vertical ? long : host.thick
    readonly property int open: ViewPlaces.openOn(host.screenName)
    readonly property var openAt: plan.tiles.find(t => t.id === open) ?? null

    // It is only true as long as somebody looks again.
    property bool counted: false
    function count() { if (awake !== counted) { ViewPlaces.watchers += awake ? 1 : -1; counted = awake } }
    onAwakeChanged: { count(); if (awake) ViewPlaces.look() }
    onPointedChanged: if (pointed) ViewPlaces.look()
    Component.onCompleted: count()
    Component.onDestruction: { if (counted) ViewPlaces.watchers--; host?.hold(root, false) }

    readonly property int over: { // the workspace something is carried over
        if (!held) return 0;
        const p = (vertical ? point.y : point.x) + strip.offset, q = vertical ? point.x : point.y;
        if (q < -20 || q > (vertical ? width : height) + 20) return 0;
        return plan.tiles.find(t => p >= t.from - gap / 2 && p <= t.from + t.size + gap / 2)?.id ?? 0;
    }
    function drop() {
        const w = held, to = over;
        held = null;
        if (w && to > 0 && to !== w.place) { Sounds.play("press"); TaskbarApps.moveTo(w.window, to) }
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        property real turned: 0
        onWheel: event => {
            turned += event.angleDelta.y;
            if (Math.abs(turned) < 120) return;
            const ids = root.plan.tiles.filter(t => t.screen.name === root.host.screenName).map(t => t.id), i = ids.indexOf(root.open) + (turned > 0 ? -1 : 1);
            turned = 0;
            if (i >= 0 && i < ids.length) ViewPlaces.go(ids[i]);
        }
    }
    ViewStrip {
        id: strip
        anchors.fill: parent
        vertical: root.vertical; length: root.plan.length; tone: root.tone; still: !!root.held
        from: root.openAt?.from ?? 0; to: from + (root.openAt?.size ?? 0)
        Repeater {
            model: ScriptModel { objectProp: "key"; values: root.plan.tiles }
            Item {
                id: tile
                required property var modelData
                readonly property int place: modelData.id
                readonly property var screen: modelData.screen
                readonly property bool here: ViewPlaces.shown.includes(place)
                readonly property bool aimed: root.over === place
                readonly property var windows: ViewPlaces.windows.filter(w => w.place === place)
                readonly property real scale_: width / screen.w
                property real from: modelData.from
                property bool ready: false
                property real grown: 0
                Component.onCompleted: { ready = true; grown = 1 }
                Behavior on grown { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                Behavior on from { enabled: tile.ready; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                opacity: grown
                x: root.vertical ? (strip.width - width) / 2 : from; y: root.vertical ? from : (strip.height - height) / 2
                width: root.vertical ? modelData.tall : modelData.size; height: root.vertical ? modelData.size : modelData.tall
                Rectangle {
                    anchors.fill: parent
                    radius: Settings.o.hologram ? 0 : 3
                    color: tile.aimed ? Qt.alpha(Theme.amber, 0.25) : Qt.alpha(tile.here ? root.tone : Theme.ink, tile.here ? 0.13 : 0.45)
                    border { width: 1; color: tile.aimed ? Theme.amber : tile.here ? root.tone : Qt.alpha(ground.containsMouse ? root.tone : Theme.steel, 0.7) }
                    Behavior on color { ColorAnimation { duration: Theme.fast } }
                }
                Mirai.Label {
                    anchors.centerIn: parent
                    visible: root.opt("numbers") && (tile.windows.length === 0 || tile.aimed)
                    text: tile.place; track: 0; font.pixelSize: Math.min(root.mid, tile.height * 0.6); color: tile.aimed ? Theme.amber : tile.here ? root.tone : Theme.dim
                }
                MouseArea {
                    id: ground
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    Accessible.role: Accessible.Button
                    Accessible.name: "Workspace " + tile.place
                    Accessible.onPressAction: ViewPlaces.go(tile.place)
                    onEntered: Sounds.play("hover")
                    onClicked: { Sounds.play("press"); ViewPlaces.go(tile.place) }
                }
                property var pointedAt: null
                Repeater {
                    // The one used last lies on top, and what floats above the others.
                    model: ScriptModel { objectProp: "key"; values: tile.windows }
                    Item {
                        id: one
                        required property var modelData
                        readonly property var client: modelData.client
                        readonly property bool lit: modelData.window.activated
                        z: (client.fullscreen ? 2000 : client.floating ? 1000 : 0) + 500 - Math.min(499, Math.max(0, client.focusHistoryID ?? 0))
                        // Whole pixels, or the lines blur.
                        property real x0: Math.round((client.at[0] - tile.screen.x) * tile.scale_)
                        property real y0: Math.round((client.at[1] - tile.screen.y) * tile.scale_)
                        property real x1: Math.round((client.at[0] + client.size[0] - tile.screen.x) * tile.scale_)
                        property real y1: Math.round((client.at[1] + client.size[1] - tile.screen.y) * tile.scale_)
                        property bool ready: false
                        Component.onCompleted: ready = true
                        Behavior on x0 { enabled: one.ready; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                        Behavior on y0 { enabled: one.ready; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                        Behavior on x1 { enabled: one.ready; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                        Behavior on y1 { enabled: one.ready; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                        x: Math.max(0, x0); y: Math.max(0, y0)
                        width: Math.max(3, Math.min(tile.width, x1) - x); height: Math.max(3, Math.min(tile.height, y1) - y)
                        opacity: root.held?.key === modelData.key ? 0.25 : 1
                        Rectangle {
                            anchors.fill: parent
                            radius: Settings.o.hologram ? 0 : 2
                            color: Qt.tint(Theme.ink, Qt.alpha(one.lit ? root.tone : Theme.steel, one.lit ? 0.45 : area.containsMouse ? 0.75 : 0.4))
                            border { width: 1; color: one.lit || area.containsMouse ? root.tone : Qt.alpha(Theme.dim, 0.7) }
                        }
                        Mirai.HoloIcon {
                            anchors.centerIn: parent
                            implicitSize: Math.round(Math.min(one.width - 2, one.height - 2, 22 * root.unit))
                            width: Math.max(0, implicitSize); height: width
                            visible: root.opt("icons") && width >= 7
                            source: ViewPlaces.icon(one.modelData.appId)
                            lit: area.containsMouse ? 1 : 0
                        }
                        MouseArea {
                            id: area
                            anchors.fill: parent
                            hoverEnabled: true
                            preventStealing: true
                            cursorShape: root.held ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                            property point from
                            property bool carried: false
                            onContainsMouseChanged: if (containsMouse) tile.pointedAt = one.modelData; else if (tile.pointedAt?.key === one.modelData.key) tile.pointedAt = null
                            onPressed: event => { from = Qt.point(event.x, event.y); carried = false }
                            onPositionChanged: event => {
                                if (!pressed) return;
                                if (!carried && Math.hypot(event.x - from.x, event.y - from.y) > 6) { carried = true; root.held = one.modelData; root.host.hold(root, true) }
                                if (carried) root.point = mapToItem(root, event.x, event.y);
                            }
                            onReleased: if (carried) { root.host.hold(root, false); root.drop() }
                            onCanceled: { root.host.hold(root, false); root.held = null }
                            onClicked: if (!carried) { Sounds.play("press"); ViewPlaces.go(tile.place) }
                        }
                    }
                }
                BitTip { target: tile; host: root.host; wanted: !root.held && (ground.containsMouse || !!tile.pointedAt)
                    text: tile.pointedAt ? tile.pointedAt.window.title : "Workspace " + tile.place + (tile.windows.length ? "" : ", empty") }
            }
        }
    }
    ViewGhost { item: root.held; at: root.point; size: Math.min(root.across, 26 * root.unit) }
}
