import QtQuick
import Quickshell
import qs.core

// The place of one part in a panel. It comes and goes by growing, so that the
// others move aside, and passes on what the user wants a click to do.
Item {
    id: root
    required property var modelData // { key, me, leaving }
    required property Item strip
    readonly property var host: strip.host
    readonly property var me: modelData.me
    readonly property string kind: me.kind
    readonly property bool vertical: host.vertical
    readonly property Item part: load.item
    readonly property bool held: Panels.drag?.id === me.id && me.id !== ""
    function opt(key) { return Panels.partOpt(me, key) }

    readonly property bool seen: {
        if (Panels.editing) return true;
        switch (opt("seen")) {
        case "hover": return host.hovered || host.holding;
        case "windows": return !host.bare;
        case "empty": return host.bare;
        }
        return true;
    }
    readonly property bool flexible: part?.flexible ?? false
    // The most it takes, for those that shorten themselves to the room there is.
    readonly property real cap: kind === "title" ? opt("most") : kind === "media" ? opt("width") : kind === "run" ? 320 : 0
    // Some share what is left: this is what each would take if nobody else wanted any.
    readonly property real ideal: part?.ideal ?? 0
    readonly property bool wanted: !modelData.leaving && !held && (Panels.editing || (seen && !Panels.hidden(me.id) && (part?.wanted ?? false)))
    readonly property bool zooms: (part?.zooms ?? false) && host.magnify > 0
    property bool ready: false
    property real grown: 0
    Behavior on grown { enabled: root.ready && Theme.slow > 0; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
    readonly property bool growing: grown > 0 && grown < 1
    Binding { target: root; property: "grown"; value: root.wanted ? 1 : 0; when: root.ready || !root.strip.settled }
    Component.onCompleted: { grown = strip.settled ? 0 : wanted ? 1 : 0; ready = true }
    onGrownChanged: if (grown === 0 && modelData.leaving) strip.forget(modelData.key)

    // What it would take, all grown.
    readonly property real wish: {
        const size = part ? (vertical ? part.implicitHeight : part.implicitWidth) : 0;
        return Panels.editing ? Math.max(flexible ? 24 : 28, size) : size;
    }
    readonly property real before: opt("before") ?? 0
    readonly property real after: opt("after") ?? 0

    // Where it goes. `rest` is without the pointer, and slides there.
    readonly property var place: strip.plan.at[modelData.key] ?? null
    property real rest: 0
    readonly property real target: place?.from ?? rest
    onTargetChanged: rest = target
    Behavior on rest { enabled: root.ready && root.strip.settled && !root.strip.moving && Theme.slow > 0; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
    property real size: 0
    onPlaceChanged: if (place) size = place.size
    property real there: place ? 1 : 0 // 0 when there is no room for it
    Behavior on there { enabled: root.ready && Theme.fast > 0; NumberAnimation { duration: Theme.fast } }
    readonly property real start: strip.project(rest)
    readonly property real end: strip.project(rest + size)
    readonly property real zoom: zooms && size > 0 ? (end - start) / size : 1

    visible: (grown > 0 && there > 0) || held || modelData.leaving
    opacity: held ? 0 : Math.min(1, grown * 1.4) * there * opt("strength") / 100 * (Panels.editing ? 0.8 : 1)
    x: vertical ? 0 : start
    y: vertical ? start : 0
    width: vertical ? parent.width : Math.max(0, end - start)
    height: vertical ? Math.max(0, end - start) : parent.height
    clip: growing && !zooms
    // Icons grow away from the edge, out of the panel.
    // The handler is not for hovering: without one Qt takes for granted that nothing
    // in the panel is outside of it, and does not look here for clicks.
    Item { id: tall; HoverHandler { blocking: false; enabled: root.zooms } readonly property real more: root.zooms ? root.host.icon * root.host.magnify : 0; x: root.vertical && root.host.far ? -more : 0; y: !root.vertical && root.host.far ? -more : 0; width: parent.width + (root.vertical ? more : 0); height: parent.height + (root.vertical ? 0 : more) }
    readonly property Region hit: Region { item: root.zooms ? tall : null }

    HoverHandler { // for rules that ask for it
        blocking: false; enabled: Panels.asks.includes("pointed")
        onHoveredChanged: if (hovered) Panels.pointedAt = root.me.id; else if (Panels.pointedAt === root.me.id) Panels.pointedAt = ""
    }

    /// As a click would.
    function press() {
        if (opt("onClick") !== "own") Panels.act(opt("onClick"), opt("command"), host.screenName);
        else if (part) part.clicked(Qt.LeftButton);
    }

    // A finger has no right button: held still it opens the menu, and is no click then.
    property bool heldLong: false
    Timer { id: lifted; interval: 500; onTriggered: root.heldLong = false }
    TapHandler {
        enabled: !Panels.editing
        acceptedDevices: PointerDevice.TouchScreen
        onLongPressed: { root.heldLong = true; root.menu(point.position.x, point.position.y) }
        onPressedChanged: if (!pressed && root.heldLong) lifted.restart()
    }

    // Beneath the part: what it leaves, it gets.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: root.part?.ownInput ? Qt.MiddleButton | Qt.RightButton : Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        enabled: !Panels.editing && !root.flexible && root.place !== null && !root.heldLong
        onClicked: event => {
            if (event.button === Qt.RightButton) root.menu(event.x, event.y);
            else if (root.part) { if (event.button === Qt.LeftButton) Sounds.play("press"); root.part.clicked(event.button) }
        }
        onWheel: event => {
            if (root.opt("onWheel") !== "own" || !root.part) { event.accepted = false; return }
            root.part.scrolled(event.angleDelta.y > 0);
            event.accepted = root.scrolls;
        }
    }
    // A part that does nothing with it leaves it to the panel.
    readonly property bool scrolls: ["run", "made", "workspaces", "media", "weather", "clock"].includes(kind)
    function menu(x, y) { const p = mapToItem(null, x, y), at = host.toScreen(p.x, p.y); Panels.menu(host.screenName, at.x, at.y, host.pid, me.id) }

    Loader {
        id: load
        readonly property var panelHost: root.host
        enabled: !root.heldLong
        anchors.fill: parent
        asynchronous: false
        // A new row begins with the data of its neighbour, and gets its own right after.
        readonly property string kind: root.kind
        onKindChanged: if (done) wear()
        property bool done: false
        Component.onCompleted: { done = true; wear() }
        function wear() {
            if (!Panels.kind(kind)) return;
            setSource(Qt.resolvedUrl("parts/" + kind[0].toUpperCase() + kind.slice(1) + ".qml"), {
                host: root.host, me: Qt.binding(() => root.me), begin: Qt.binding(() => root.rest), zoom: Qt.binding(() => root.zoom), room: Qt.binding(() => root.strip.roomFor(root.modelData.key)) });
        }
        onStatusChanged: if (status === Loader.Error) console.warn("panel part", root.kind, "cannot be shown")
    }

    // Above it: only the buttons the user gave another meaning.
    readonly property int taken: (opt("onClick") !== "own" ? Qt.LeftButton : 0) | (opt("onMiddle") !== "own" ? Qt.MiddleButton : 0)
    MouseArea {
        anchors.fill: parent
        z: 2
        visible: !Panels.editing && (root.taken !== 0 || root.opt("onWheel") !== "own")
        acceptedButtons: root.taken
        onClicked: event => { Sounds.play("press"); Panels.act(root.opt(event.button === Qt.LeftButton ? "onClick" : "onMiddle"), root.opt("command"), root.host.screenName) }
        onWheel: event => { if (root.opt("onWheel") === "own") event.accepted = false; else Panels.scroll(root.opt("onWheel"), event.angleDelta.y > 0) }
    }

    Loader {
        id: handle
        anchors.fill: parent
        z: 5
        active: Panels.editing && !root.modelData.leaving
        Component.onCompleted: wear()
        onActiveChanged: wear()
        function wear() { if (active) setSource(Qt.resolvedUrl("edit/Handle.qml"), { host: root.host, me: Qt.binding(() => root.me), slot: root }) }
    }
}
