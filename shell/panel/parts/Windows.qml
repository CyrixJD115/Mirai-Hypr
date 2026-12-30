import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.core
import qs.parts as Mirai
import qs.services

// The open windows as small pictures of themselves, by workspace. A picture is
// taken anew every few seconds and only of what can be seen; nothing runs in
// between, and nothing at all while the panel is out of sight.
BitPart {
    id: root
    ownInput: true
    readonly property var all: ViewPlaces.windows.filter(w => opt("from") === "all" || w.away || w.screen === host.screenName)
    wanted: all.length > 0
    readonly property real across: Math.max(14, host.thick - (host.thick >= 32 ? 10 : 4))
    readonly property real gap: host.thick >= 32 ? 4 : 2
    readonly property real label: opt("numbers") ? Math.round(small * 1.3) : 0
    readonly property real avail: Math.min(room, opt("width"))
    readonly property bool dragging: !!held
    property var held: null // the one that is carried
    property point point: Qt.point(0, 0)
    readonly property int open: ViewPlaces.openOn(host.screenName)

    function shape(w) { // along, when it fills the panel
        const s = w.client.size, r = s[0] > 0 && s[1] > 0 ? s[0] / s[1] : 1.6;
        return vertical ? Math.max(across * 0.4, Math.min(across * 1.6, across / r)) : Math.max(across * 0.5, Math.min(across * 2.2, across * r));
    }
    /// The groups as they would be with all the room: { groups, sum, fixed }. It has to
    /// stand without `room`, as others get theirs from it.
    readonly property var natural: {
        const groups = [], pad = gap;
        for (const w of all) {
            let g = groups[groups.length - 1];
            if (g?.key !== w.group) groups.push(g = { key: w.group, place: w.place, name: w.name, away: w.away, windows: [] });
            g.windows.push(w);
        }
        if (dragging) groups.push({ key: "+", place: ViewPlaces.fresh(), name: "+", windows: [] });
        let sum = 0, fixed = -gap * 2;
        for (const g of groups) {
            fixed += gap * 2 + pad * 2 + label + Math.max(0, g.windows.length - 1) * gap + (g.windows.length ? 0 : across * 0.6);
            for (const w of g.windows) sum += shape(w);
        }
        return { groups: groups, sum: sum, fixed: fixed };
    }
    /// { at: { key: { from, size, tall } }, groups: [{ key, place, name, from, size }], length }
    readonly property var plan: {
        const sum = natural.sum, fixed = natural.fixed, groups = natural.groups.map(g => Object.assign({}, g)), pad = gap;
        // Smaller first; what is still too long slides.
        const k = sum > 0 ? Math.max(Math.min(1, 20 / across), 0.55, Math.min(1, (avail - fixed) / sum)) : 1;
        const at = {};
        let x = 0;
        for (const g of groups) {
            g.from = x;
            x += pad + label;
            g.windows.forEach((w, i) => { const size = Math.max(14, shape(w) * k); at[w.key] = { from: x, size: size, tall: across * k, group: g.key }; x += size + (i < g.windows.length - 1 ? gap : 0) });
            if (!g.windows.length) x += across * 0.6;
            x += pad;
            g.size = x - g.from;
            x += gap * 2;
        }
        return { at: at, groups: groups, length: Math.max(0, x - gap * 2) };
    }
    /// What it would take if nothing else wanted room. It says so without looking at `room`.
    readonly property real ideal: Math.min(opt("width"), Math.ceil(Math.max(0, natural.sum + natural.fixed)))
    readonly property real long: Math.ceil(Math.min(avail, plan.length))
    implicitWidth: vertical ? host.thick : long
    implicitHeight: vertical ? long : host.thick

    readonly property var active: all.find(w => w.window.activated) ?? null
    readonly property var activeAt: active ? plan.at[active.key] ?? null : null
    readonly property string over: { // the group something is carried over
        if (!held) return "";
        const p = (vertical ? point.y : point.x) + strip.offset, q = vertical ? point.x : point.y;
        if (q < -20 || q > (vertical ? width : height) + 20) return "";
        return plan.groups.find(g => p >= g.from - gap && p <= g.from + g.size + gap)?.key ?? "";
    }
    function drop() {
        const w = held, g = plan.groups.find(g => g.key === over);
        held = null;
        if (!w || !g || g.key === w.group) return;
        Sounds.play("press");
        if (g.away) TaskbarApps.putAway(w.window);
        else TaskbarApps.moveTo(w.window, g.place || JSON.stringify(g.key));
    }
    function step(by) {
        const list = all.filter(w => !w.away);
        if (!list.length) return;
        const i = list.findIndex(w => w.window.activated);
        TaskbarApps.show(list[i < 0 ? 0 : (i + by + list.length) % list.length].window, host.screenName);
    }

    // ---- pictures ----

    readonly property bool moving: awake && opt("every") > 0 && Settings.o.motion && !Motion.paused
    function take(which) {
        if (!awake) return;
        for (let i = 0; i < pictures.count; i++) { const p = pictures.itemAt(i); if (p && !p.leaving && (!which || which(p))) p.take() }
    }
    Timer { interval: root.opt("every") * 1000; repeat: true; running: root.moving; onTriggered: root.take(p => p.seen) }
    // Once more after another one came to the front or something moved.
    Timer { id: soon; interval: 500; onTriggered: root.take(p => p.seen) }
    // By its name: a picture taken is news to Hyprland, and must not lead to another.
    readonly property string front: active?.key ?? ""
    onFrontChanged: soon.restart()
    onOpenChanged: soon.restart()
    onAwakeChanged: if (awake) soon.restart()

    MouseArea { // below everything: the wheel
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        property real turned: 0
        onWheel: event => { turned += event.angleDelta.y; if (Math.abs(turned) >= 120) { root.step(turned > 0 ? -1 : 1); turned = 0 } }
    }
    BitStay { id: stay; values: root.all; key: "key" }
    ViewStrip {
        id: strip
        anchors.fill: parent
        vertical: root.vertical; length: root.plan.length; tone: root.tone; still: root.dragging
        from: root.activeAt?.from ?? 0; to: from + (root.activeAt?.size ?? 0)
        Repeater { // the workspaces
            model: ScriptModel { objectProp: "key"; values: root.plan.groups }
            Item {
                id: group
                required property var modelData
                readonly property bool here: modelData.place > 0 && modelData.place === root.open
                readonly property bool aimed: root.over === modelData.key
                property real from: modelData.from
                property real size: modelData.size
                property bool ready: false
                Component.onCompleted: ready = true
                Behavior on from { enabled: group.ready; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                Behavior on size { enabled: group.ready; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                x: root.vertical ? 0 : from; y: root.vertical ? from : 0
                width: root.vertical ? strip.width : size; height: root.vertical ? size : strip.height
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: root.host.thick >= 32 ? 2 : 0
                    radius: Settings.o.hologram ? 0 : 6
                    color: Qt.alpha(group.aimed ? Theme.amber : root.tone, group.aimed ? 0.28 : group.here ? 0.16 : pick.containsMouse ? 0.12 : 0.05)
                    Behavior on color { ColorAnimation { duration: Theme.fast } }
                }
                Rectangle { // towards the desktop
                    property real lit: group.here || group.aimed ? 1 : 0
                    Behavior on lit { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                    width: root.vertical ? 2 : parent.width * lit; height: root.vertical ? parent.height * lit : 2
                    x: root.vertical ? (root.host.far ? 0 : parent.width - 2) : (parent.width - width) / 2
                    y: root.vertical ? (parent.height - height) / 2 : root.host.far ? 0 : parent.height - 2
                    color: group.aimed ? Theme.amber : root.tone
                }
                Mirai.Label {
                    visible: root.label > 0
                    x: root.vertical ? 0 : root.gap; y: root.vertical ? root.gap : 0
                    width: root.vertical ? parent.width : root.label; height: root.vertical ? root.label : parent.height
                    horizontalAlignment: Text.AlignHCenter
                    text: group.modelData.key === "+" ? "+" : group.modelData.place || (group.modelData.away ? "–" : "∗")
                    track: 0; font.pixelSize: root.small; color: group.aimed ? Theme.amber : group.here ? root.tone : Theme.dim
                }
                MouseArea {
                    id: pick
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: group.modelData.place > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                    Accessible.role: Accessible.Button
                    Accessible.name: "Workspace " + group.modelData.name
                    onClicked: if (group.modelData.place > 0) { Sounds.play("press"); ViewPlaces.go(group.modelData.place) }
                }
            }
        }
        Repeater {
            id: pictures
            model: ScriptModel { objectProp: "key"; values: stay.slots }
            Item {
                id: one
                required property var modelData
                readonly property bool leaving: modelData.leaving
                property var w: null // the last there was, while it folds up
                readonly property var now: modelData.item
                onNowChanged: if (now) w = now
                readonly property var spot: root.plan.at[modelData.key] ?? null
                readonly property bool seen: !!w && ViewPlaces.shown.includes(w.place)
                readonly property bool lit: w?.window?.activated ?? false
                function take() { if (view.hasContent) view.captureFrame() }
                property real from: 0
                property real size: 20
                property real tall: 20
                property bool ready: false
                property real grown: 0
                onSpotChanged: place()
                function place() { if (spot) { from = spot.from; size = spot.size; tall = spot.tall } }
                Component.onCompleted: { if (now) w = now; place(); ready = true; grown = 1 }
                onLeavingChanged: if (leaving) grown = 0; else grown = 1
                onGrownChanged: if (grown === 0 && leaving) stay.forget(modelData.key)
                Behavior on grown { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                Behavior on from { enabled: one.ready; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                Behavior on size { enabled: one.ready; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                Behavior on tall { enabled: one.ready; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                x: root.vertical ? (strip.width - width) / 2 : from; y: root.vertical ? from : (strip.height - height) / 2
                width: root.vertical ? tall : size; height: root.vertical ? size : tall
                opacity: grown * (root.held?.key === modelData.key ? 0.25 : w?.away ? 0.55 : 1)
                scale: 0.6 + 0.4 * grown
                Rectangle { anchors.fill: parent; color: Theme.ink; radius: Settings.o.hologram ? 0 : 3 }
                ScreencopyView {
                    id: view
                    anchors.centerIn: parent
                    captureSource: one.w?.window ?? null
                    live: false
                    constraintSize: Qt.size(one.width - 2, one.height - 2)
                    // A window is many times as large: halved step by step, or it is noise.
                    layer { enabled: hasContent; mipmap: true; smooth: true; textureSize: Qt.size(Math.ceil(width * 6), Math.ceil(height * 6)) }
                    opacity: hasContent ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.slow } }
                }
                Rectangle {
                    anchors.fill: parent
                    color: "transparent"; radius: Settings.o.hologram ? 0 : 3
                    border { width: one.lit ? 2 : 1; color: one.lit ? root.tone : area.containsMouse ? Qt.alpha(root.tone, 0.8) : Qt.alpha(Theme.steel, 0.8) }
                }
                Mirai.HoloIcon {
                    readonly property bool alone: !view.hasContent || root.across < 24
                    implicitSize: Math.round(Math.min(Math.min(one.width, one.height) * (alone ? 0.8 : 0.5), 20 * root.unit))
                    width: implicitSize; height: implicitSize
                    visible: root.opt("icons") || !view.hasContent
                    x: alone ? (one.width - width) / 2 : one.width - width - 2; y: alone ? (one.height - height) / 2 : one.height - height - 2
                    source: one.w ? ViewPlaces.icon(one.w.appId) : ""
                    lit: area.containsMouse ? 1 : 0
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    enabled: !one.leaving
                    hoverEnabled: true
                    preventStealing: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                    Accessible.role: Accessible.Button
                    Accessible.name: one.w?.window?.title ?? ""
                    Accessible.onPressAction: TaskbarApps.show(one.w.window, root.host.screenName)
                    property point from
                    property bool carried: false
                    onEntered: Sounds.play("hover")
                    onPressed: event => { from = Qt.point(event.x, event.y); carried = false }
                    onPositionChanged: event => {
                        if (!(pressedButtons & Qt.LeftButton)) return;
                        if (!carried && Math.hypot(event.x - from.x, event.y - from.y) > 8) { carried = true; root.held = one.w; root.host.hold(root, true) }
                        if (carried) root.point = mapToItem(root, event.x, event.y);
                    }
                    onReleased: if (carried) { root.host.hold(root, false); root.drop() }
                    onCanceled: { root.host.hold(root, false); root.held = null }
                    onClicked: event => {
                        if (carried) return;
                        Sounds.play("press");
                        if (event.button === Qt.MiddleButton) one.w.window.close();
                        else TaskbarApps.show(one.w.window, root.host.screenName);
                    }
                }
                BitPopup {
                    target: one; host: root.host; tone: root.tone; margin: 10; wait: 350; reachable: false
                    wanted: root.opt("peek") && area.containsMouse && !area.pressed && !root.dragging && !one.leaving
                    Column {
                        spacing: 7
                        ScreencopyView { // moves while it is looked at
                            anchors.horizontalCenter: parent.horizontalCenter
                            captureSource: one.w?.window ?? null
                            live: !Motion.paused
                            constraintSize: Qt.size(320, 200)
                            layer { enabled: hasContent; mipmap: true; smooth: true; textureSize: Qt.size(Math.ceil(width * 3), Math.ceil(height * 3)) }
                        }
                        Mirai.Label { width: Math.min(implicitWidth, 320); text: one.w?.window?.title ?? ""; color: Theme.fg; track: 0.2; font.pixelSize: 12 }
                    }
                }
                BitTip { target: one; host: root.host; text: one.w?.window?.title ?? ""; wanted: !root.opt("peek") && area.containsMouse && !area.pressed && !root.dragging && !one.leaving }
            }
        }
    }
    ViewGhost { item: root.held; at: root.point; size: Math.min(root.across, 30 * root.unit) }
    Component.onDestruction: host?.hold(root, false)
}
