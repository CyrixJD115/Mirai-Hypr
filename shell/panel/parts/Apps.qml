pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.core
import qs.panel
import qs.services as II

// Pinned apps and open windows. The icons keep a place at rest; the panel says
// where that place is once those under the pointer have grown.
Part {
    id: root
    zooms: true
    ownInput: true
    wanted: shelf.entries.length > 0
    implicitWidth: vertical ? thick : plan.length
    implicitHeight: vertical ? plan.length : thick

    readonly property alias apps: shelf
    readonly property real thick: host.thick
    readonly property real iconSize: Math.round(Math.min(host.icon, Math.max(12, thick - Math.max(6, thick * 0.14))))
    readonly property real pitch: iconSize + Math.max(3, Math.round(iconSize * 0.22))
    readonly property bool titled: !vertical && opt("titles") === true

    AppModel { id: shelf; host: root.host; me: root.me }
    AppCard { id: popup; host: root.host; apps: shelf }

    // ---- places at rest ----

    // When there are many the titles give way first, then the room between and
    // the size of the icons, and at last those at the end go into one entry.
    readonly property var plan: {
        const all = shelf.entries, divide = opt("divide") && all.some(e => e.pinned) && all.some(e => !e.pinned)
        const line = divide ? 0.3 : 0, words = titled ? all.filter(e => e.windows.length).length : 0
        let wide = words ? opt("titleWidth") : 0, one = pitch, shown = all, more = null
        const long = () => (shown.length + (more ? 1 : 0) + line) * one + words * wide
        if (long() > room && words) { wide = Math.max(0, (room - (all.length + line) * one) / words); if (wide < 40) wide = 0 }
        if (long() > room) one = Math.max(pitch * 0.6, room / (all.length + line))
        if (long() > room + 0.5) {
            const fit = Math.max(0, Math.floor(room / one - line) - 1)
            shown = all.slice(0, fit)
            more = all.slice(fit)
        }
        let at = 0, before = null
        const cells = [], put = (key, kind, entry, length, title) => { cells.push({ key, kind, entry, from: at, length, title }); at += length }
        for (const e of shown) {
            if (divide && before?.pinned && !e.pinned) put("divide", "divide", null, one * 0.3, 0)
            const title = titled && e.windows.length ? wide : 0
            put(e.key, "app", e, one + title, title)
            before = e
        }
        if (more) put("more", "app", { key: "more", appId: "", pinned: false, windows: [], more }, one, 0)
        return { cells, length: at, one }
    }
    readonly property real base: iconSize * plan.one / pitch // of an icon at rest

    // One that is gone stays until it has been erased.
    property var drawn: []
    onPlanChanged: {
        const now = plan.cells, gone = drawn.filter(c => c.kind === "app" && !now.some(n => n.key === c.key)).map(c => c.gone ? c : Object.assign({}, c, { gone: true }))
        drawn = Settings.o.motion ? [...now, ...gone] : now
    }
    property var erased: []
    function forget(key) { erased.push(key); Qt.callLater(sweep) }
    function sweep() { const out = erased; erased = []; drawn = drawn.filter(c => !c.gone || !out.includes(c.key)) }

    readonly property real origin: host.strip ? host.strip.project(begin) : 0
    function project(at) { return host.strip ? host.strip.project(begin + at) - origin : at }

    /// The place at rest of what is now at `along`.
    function restOf(along) {
        let low = Math.min(0, along) - 400, high = Math.max(plan.length, along) + 400
        for (let i = 0; i < 24; i++) { const middle = (low + high) / 2; if (project(middle) < along) low = middle; else high = middle }
        return low
    }

    // ---- dragging one ----

    property real dragAt: 0
    function drag(cell, point) {
        if (!shelf.held) shelf.grab(cell.modelData.entry)
        const p = root.mapFromItem(host.contentItem, point.x, point.y)
        const along = vertical ? p.y : p.x, across = vertical ? p.x : p.y
        dragAt = along
        // Well outside of the panel nothing is changed.
        if (across < -thick * 1.5 || across > thick * 2.5) { shelf.dragTo(-1); return }
        const at = restOf(along), own = plan.cells.find(c => c.kind === "app" && c.entry.appId.toLowerCase() === shelf.held.toLowerCase()), half = (own?.length ?? pitch) / 2
        const others = plan.cells.filter(c => c.kind === "app" && c.entry.pinned && c.entry.appId.toLowerCase() !== shelf.held.toLowerCase())
        // One that is only open is pinned when it is let go among the pins.
        const last = others[others.length - 1]
        const pinned = II.TaskbarApps.indexIn(shelf.savedPins, shelf.held) >= 0
        if (!pinned && (!last || at > last.from + last.length)) { shelf.dragTo(-1); return }
        // The list has each app once, though it may show several windows of it.
        const ids = []
        let index = 0
        for (const c of others) {
            const id = c.entry.appId.toLowerCase()
            if (ids.includes(id)) continue
            ids.push(id)
            // Past the middle of a neighbour with its nearer end: they change places.
            if ((own && c.from > own.from ? at + half : at - half) > c.from + c.length / 2) index = shelf.pins.filter(p => p.toLowerCase() !== shelf.held.toLowerCase()).findIndex(p => p.toLowerCase() === id) + 1
        }
        shelf.dragTo(index)
    }

    // ---- what is dropped here ----

    property string target: "" // the entry a file is held over
    DropArea {
        anchors.fill: parent
        enabled: !Panels.editing
        function under(at) { const along = root.vertical ? at.y : at.x; return root.plan.cells.find(c => c.kind === "app" && !c.entry.more && root.project(c.from) <= along && along < root.project(c.from + c.length)) ?? null }
        function desktopId(drop) {
            if (drop.formats.includes("application/x-mirai-app")) return drop.getDataAsString("application/x-mirai-app")
            const one = drop.hasUrls && drop.urls.length === 1 ? decodeURIComponent(String(drop.urls[0])) : ""
            return one.endsWith(".desktop") ? one.split("/").pop().replace(/\.desktop$/, "") : ""
        }
        onEntered: drag => { drag.accepted = drag.hasUrls || drag.formats.includes("application/x-mirai-app"); if (drag.accepted) root.host.hold(root, true) }
        onPositionChanged: drag => root.target = desktopId(drag) ? "" : under(drag)?.key ?? ""
        onExited: { root.target = ""; root.host.hold(root, false) }
        onDropped: drop => {
            const cell = under(drop), id = desktopId(drop)
            root.target = ""
            root.host.hold(root, false)
            if (id) {
                const index = cell?.entry.pinned ? II.TaskbarApps.indexIn(shelf.savedPins, cell.entry.appId) : -1
                shelf.pinAt(id, index)
                drop.accept(Qt.CopyAction)
            } else if (cell && drop.hasUrls) {
                const entry = shelf.entryOf(cell.entry.appId)
                if (!entry) return
                II.TaskbarApps.openWith(entry, Array.from(drop.urls))
                drop.accept(Qt.CopyAction)
            }
        }
        Component.onDestruction: root.host?.hold(root, false)
    }
    // Held still over an open one: it comes to the front, to be dropped into.
    Timer {
        running: root.target !== ""
        interval: 650
        onTriggered: { const e = root.plan.cells.find(c => c.key === root.target)?.entry; if (e?.windows.length) shelf.show(e.windows.find(w => w.activated) ?? e.windows[0]) }
    }

    Repeater {
        model: ScriptModel { objectProp: "key"; values: root.drawn }
        Item {
            id: cell
            required property var modelData
            readonly property bool gone: modelData.gone === true
            readonly property bool held: modelData.kind === "app" && shelf.held !== "" && modelData.entry.appId === shelf.held && !gone
            property bool settled: false
            Component.onCompleted: { grow(gone ? 0 : 1); Qt.callLater(() => { if (cell) cell.settled = true }) }

            property real at: modelData.from
            property real length: modelData.length
            property real grown: 0
            onGoneChanged: grow(gone ? 0 : 1)
            // It turns around where it is when an app closes while it still arrives.
            function grow(to) {
                growth.stop()
                if (grown === to || Theme.slow <= 0) { grown = to; done(); return }
                growth.from = grown; growth.to = to
                growth.start()
            }
            function done() { if (gone && grown === 0) root.forget(modelData.key) }
            NumberAnimation { id: growth; target: cell; property: "grown"; duration: Theme.slow * 1.3; easing.type: Easing.InOutQuad; onFinished: cell.done() }
            Behavior on at { enabled: cell.settled && Theme.slow > 0; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
            Behavior on length { enabled: cell.settled && Theme.slow > 0; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }

            readonly property real start: root.project(at)
            readonly property real along: root.project(at + length) - start
            readonly property real icon: root.base + Math.max(0, along - length)
            readonly property real edgeRoom: (root.thick - root.base) / 2
            readonly property real across: modelData.kind === "app" ? Math.max(root.thick, edgeRoom + icon + 2) : root.thick
            property real loose: held ? 1 : 0 // 1 is under the pointer; let go, it glides to its place
            Behavior on loose { enabled: Theme.slow > 0; NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
            readonly property real place: start + (root.dragAt - along / 2 - start) * loose
            z: loose > 0 ? 3 : 0
            width: root.vertical ? across : along
            height: root.vertical ? along : across
            x: !root.vertical ? place : root.host.far ? root.width - width : 0
            y: root.vertical ? place : root.host.far ? root.height - height : 0

            Loader {
                anchors.fill: parent
                sourceComponent: cell.modelData.kind === "divide" ? divide : app
            }
            Component {
                id: app
                AppButton {
                    host: root.host; apps: shelf; card: popup
                    entry: cell.modelData.entry
                    size: cell.icon
                    margin: cell.edgeRoom
                    words: cell.modelData.title
                    grown: cell.grown
                    held: cell.held
                    canDrag: !entry.more && !cell.gone && shelf.showsPins
                    onDragged: point => root.drag(cell, point)
                    onDropped: keep => shelf.release(keep)
                    Rectangle {
                        radius: Style.between(0, 10)
                        anchors.fill: parent; anchors.margins: 2
                        visible: root.target === cell.modelData.key
                        color: Qt.alpha(Theme.amber, 0.12); border { width: 1; color: Theme.amber }
                    }
                }
            }
            Component {
                id: divide
                Item {
                    opacity: cell.grown
                    rotation: (root.vertical ? 90 : 0) + 17
                    Row {
                        anchors.centerIn: parent
                        spacing: 3
                        Repeater {
                            model: 2
                            Rectangle { required property int index; antialiasing: true; width: 1; height: root.base * 0.7; color: Qt.alpha(index ? root.tone : Theme.dim, index ? 0.65 : 0.8) }
                        }
                    }
                }
            }
        }
    }
}
