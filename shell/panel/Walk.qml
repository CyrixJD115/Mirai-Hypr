import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.core
import qs.menu
import qs.parts

// The panels by keyboard or controller: a light on one part, which the arrows move
// and Enter presses. Into a drawer, too. It has the keyboard only while it is there.
PanelWindow {
    id: root
    property string key: "" // the host it is in
    readonly property var host: Panels.views[key] ?? null
    property int at: 0
    property var stops: [] // { item, name, press, slot }
    readonly property var stop: stops[at] ?? null
    Binding { target: Panels; property: "walkedTo"; value: root.stop?.slot?.me?.id ?? "" }
    property rect box: Qt.rect(0, 0, 0, 0)
    property bool settled: false

    screen: Quickshell.screens.find(s => s.name === (host?.screenName ?? Panels.walking)) ?? Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "furarchy-panel-walk"
    WlrLayershell.keyboardFocus: Menus.rows.length ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive

    readonly property var keys: { // on this screen, one after another
        const order = ["bottom", "top", "left", "right"]
        return Object.keys(Panels.views).filter(k => { const v = Panels.views[k]; return v && !v.leaving && v.screenName === Panels.walking && !v.inner }).sort((a, b) => order.indexOf(Panels.views[a].edge) - order.indexOf(Panels.views[b].edge))
    }
    function enter(key, last) {
        if (host) host.hold(root, false)
        settled = false
        root.key = key
        if (!host) return
        host.hold(root, true)
        seek(last === true ? -1 : 0)
        come.restart()
    }
    // What is in a panel changes while it comes, and while one is there.
    Timer { id: come; interval: 60; repeat: true; running: true; onTriggered: if (root.host) root.seek(root.at); else if (root.key) root.leave() }
    function seek(to) {
        const was = stop?.item, all = host.strip.stops()
        stops = all
        const same = all.findIndex(s => s.item === was)
        at = !settled && to < 0 ? Math.max(0, all.length - 1) : same >= 0 ? same : Math.max(0, Math.min(to, all.length - 1))
        look()
    }
    function look() {
        const it = stop?.item
        if (!it) return
        const p = it.mapToItem(null, 0, 0), q = host.toScreen(p.x, p.y), next = Qt.rect(Math.round(q.x), Math.round(q.y), Math.round(it.width), Math.round(it.height))
        if (next !== box) box = next
        if (host.out > 0.9) settled = true
    }
    function step(by) { if (stops.length) { at = (at + by + stops.length) % stops.length; Sounds.play("hover"); look() } }
    function other(by) {
        if (host?.inner) return enter(host.up.key)
        const i = keys.indexOf(key)
        if (keys.length > 1) enter(keys[(i + by + keys.length) % keys.length])
    }
    function press() {
        const s = stop
        if (!s) return
        Sounds.play("press")
        const inside = s.slot.kind === "drawer" ? Panels.inside(s.slot.me.id) : null
        s.press()
        if (inside) { go.to = inside.id + "@" + host.screenName; go.restart() } else leave()
    }
    Timer { id: go; property string to; interval: 60; onTriggered: if (Panels.views[to]) root.enter(to) }
    function back() {
        const up = host?.up
        if (!host?.inner || !up) return leave()
        const id = host.me.within
        enter(up.key)
        at = Math.max(0, stops.findIndex(s => s.slot.me.id === id))
        Panels.openDrawer(id, up.screenName, false)
        look()
    }
    function leave() { Panels.walking = "" }
    function menu() { const s = stop; if (s) Panels.menu(host.screenName, box.x, box.y + box.height, host.pid, s.slot.me.id) }
    /// Words of a controller, or of the keys.
    function act(what) {
        const e = host?.edge, upright = host?.vertical ?? false
        const along = upright ? ["up", "down"] : ["left", "right"]
        if (what === along[0]) step(-1)
        else if (what === along[1]) step(1)
        else if (["up", "down", "left", "right"].includes(what)) {
            // Away from the edge into an open drawer, or on to the next panel.
            const away = { top: "down", bottom: "up", left: "right", right: "left" }[e] === what
            if (host?.inner && !away) back()
            else if (away && stop?.slot.kind === "drawer") press()
            else other(away ? 1 : -1)
        } else if (what === "take") press()
        else if (what === "back") back()
        else if (what === "next") other(1)
        else if (what === "previous") other(-1)
        else if (what === "menu") menu()
        else if (what === "edit") { const p = host?.pid ?? "", q = stop?.slot.me.id ?? "", s = Panels.walking; leave(); Panels.edit(p, q, s) }
    }
    Component.onCompleted: if (keys.length) enter(keys[0]); else Qt.callLater(leave)
    Component.onDestruction: if (host) host.hold(root, false)
    Connections { target: Panels; function onEditingChanged() { if (Panels.editing) root.leave() } }
    Connections { target: GlobalStates; function onScreenLockedChanged() { root.leave() } }

    Process {
        running: true
        command: ["den", "pad", "all"]
        stdout: SplitParser { onRead: what => root.act(what) }
    }
    Item {
        anchors.fill: parent
        focus: true
        readonly property var words: ({ [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down", [Qt.Key_Return]: "take", [Qt.Key_Enter]: "take", [Qt.Key_Space]: "take",
            [Qt.Key_Escape]: "back", [Qt.Key_Tab]: "next", [Qt.Key_Backtab]: "previous", [Qt.Key_Menu]: "menu", [Qt.Key_M]: "menu", [Qt.Key_E]: "edit" })
        Keys.onPressed: e => {
            const word = words[e.key]
            if (word) root.act(word)
            else if (e.key === Qt.Key_Home) { root.at = 0; root.look() }
            else if (e.key === Qt.Key_End) { root.at = Math.max(0, root.stops.length - 1); root.look() }
            else if (e.key >= Qt.Key_1 && e.key <= Qt.Key_9) { if (root.stops[e.key - Qt.Key_1]) { root.at = e.key - Qt.Key_1; root.look(); root.press() } }
            else return
            e.accepted = true
        }
        Item { // it slides from one to the next
            id: light
            property bool there: root.settled && !!root.stop
            x: root.box.x - 3; y: root.box.y - 3; width: root.box.width + 6; height: root.box.height + 6
            opacity: there ? 1 : 0
            component Slide: Behavior { enabled: light.opacity > 0.3; NumberAnimation { duration: Theme.fast * 1.4; easing.type: Easing.OutCubic } }
            Slide on x {}
            Slide on y {}
            Slide on width {}
            Slide on height {}
            Behavior on opacity { NumberAnimation { duration: Theme.fast } }
            Rectangle { radius: Style.between(0, 10); anchors.fill: parent; color: Qt.alpha(Theme.neon, 0.1); border { width: 1; color: Qt.alpha(Theme.neon, 0.45) } }
            Repeater {
                model: 4
                Item {
                    required property int index
                    x: index % 2 ? light.width : 0; y: index > 1 ? light.height : 0
                    Rectangle { x: parent.index % 2 ? -width : 0; y: parent.index > 1 ? -height : 0; width: 9; height: 2; color: Theme.neon }
                    Rectangle { x: parent.index % 2 ? -width : 0; y: parent.index > 1 ? -height : 0; width: 2; height: 9; color: Theme.neon }
                }
            }
        }
        Holo { // what it is
            readonly property string edge: root.host?.edge ?? "top"
            readonly property bool tall: root.host?.vertical ?? false
            width: said.implicitWidth + 24; height: 30
            x: Math.max(8, Math.min(parent.width - width - 8, tall ? (edge === "left" ? light.x + light.width + 10 : light.x - width - 10) : light.x + light.width / 2 - width / 2))
            y: Math.max(8, Math.min(parent.height - height - 8, tall ? light.y + light.height / 2 - height / 2 : edge === "top" ? light.y + light.height + 10 : light.y - height - 10))
            open: 0; shown: light.there && said.text !== ""; cut: 8; grid: 0; flat: true
            Label { id: said; anchors.centerIn: parent; width: Math.min(implicitWidth, 420); text: root.stop?.name ?? ""; color: Theme.fg; font.pixelSize: 12; track: 0.2 }
        }
    }
}
