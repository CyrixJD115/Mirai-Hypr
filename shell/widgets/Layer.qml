import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.menu
import "Placement.js" as Placement

// All widgets of one screen, and the tools to arrange them.
Item {
    id: root
    property string screenName: ""
    property bool still: false
    // The game bar is a screen of its own, "gamebar". What is pinned there stays over the game.
    property bool gamebar: false
    property bool barOpen: true
    property bool compact: false // only the pinned ones; the rest is in the panel
    property string menuScreen: screenName // where menus come up
    readonly property var pins: { const out = []; for (let i = 0; i < all.count; ++i) { const w = all.itemAt(i); if (w && w.interactivePin) out.push(w.inputRegion) } return out }
    readonly property bool editing: Widgets.editing && !gamebar
    property string wallpaper: ""
    readonly property var selected: {
        if (editing && Widgets.picked) {
            for (let i = 0; i < all.count; ++i) {
                const w = all.itemAt(i)
                if (w?.wid === Widgets.picked) return w
            }
        }
        return null
    }
    Keys.onPressed: event => {
        if (!editing || arranger.item?.library) return
        const key = event.key, ctrl = event.modifiers & Qt.ControlModifier, shift = event.modifiers & Qt.ShiftModifier
        if (ctrl && key === Qt.Key_Z) Widgets.run([shift ? "redo" : "undo"])
        else if (ctrl && key === Qt.Key_Y) Widgets.run(["redo"])
        else if (ctrl && key === Qt.Key_F) arranger.item.browse()
        else if (key === Qt.Key_Tab || key === Qt.Key_Backtab) {
            if (all.count) {
                const ids = []
                for (let i = 0; i < all.count; ++i) ids.push(all.itemAt(i).wid)
                const current = ids.indexOf(Widgets.picked)
                Widgets.picked = ids[(ids.length + (current < 0 && shift ? 0 : current) + (shift ? -1 : 1)) % ids.length]
            }
        } else if (!selected) return
        else if (ctrl && key === Qt.Key_D) Widgets.run(["copy", selected.wid])
        else if (key === Qt.Key_Delete) Widgets.run(["remove", selected.wid])
        else if (key === Qt.Key_Return || key === Qt.Key_Enter) selected.settings()
        else if ([Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(key)) {
            if (selected.e.locked) return
            const axis = key === Qt.Key_Left || key === Qt.Key_Right ? "x" : "y"
            const by = (shift ? 10 : 1) * (key === Qt.Key_Left || key === Qt.Key_Up ? -1 : 1)
            Widgets.set(selected.wid, axis, Math.max(0, Math.min(1, selected.e[axis] + by / (axis === "x" ? width : height))))
        } else return
        event.accepted = true
    }
    // Where the other widgets are, as parts of the screen.
    function taken(id) {
        const out = []
        for (let i = 0; i < all.count; ++i) { const w = all.itemAt(i); if (w && w.wid !== id) out.push([w.e.x, w.e.y, w.width * w.scale / width, w.height * w.scale / height].map(v => +v.toFixed(3))) }
        return out
    }
    function boxes() {
        const out = []
        for (let i = 0; i < all.count; ++i) {
            const w = all.itemAt(i)
            if (w) out.push({ entry: w.e, box: w.box() })
        }
        return out
    }
    function room() {
        const top = gamebar ? 122 : 70
        return Qt.rect(34, top, width - 68, height - top - (gamebar ? 36 : 132))
    }
    function tidy() {
        const items = boxes()
        const occupied = items.filter(w => w.entry.locked).map(w => w.box)
        const changes = []
        for (const w of items.sort((a, b) => a.entry.y - b.entry.y)) {
            if (w.entry.locked) continue
            const r = Placement.find(room(), w.box.width, w.box.height, occupied, w.entry.x < 0.5 ? 0 : width, 0, true)
            if (!r) {
                Widgets.hint("Could not fit every widget. Try reducing the largest one.")
                return
            }
            occupied.push(r)
            changes.push([w.entry.id, "x", +((r.x + r.width / 2) / width).toFixed(4)])
            changes.push([w.entry.id, "y", +((r.y + r.height / 2) / height).toFixed(4)])
        }
        Widgets.setMany(changes)
    }
    signal seek(string id, string how)
    // Those that look for their own place do so with each new wallpaper.
    property string looked: ""
    onWallpaperChanged: settle.restart()
    Timer { id: settle; interval: 1500; onTriggered: { if (root.looked && root.looked !== root.wallpaper) for (const w of Widgets.list) if (!w.locked && (w.spot ?? "free") !== "free") root.seek(w.id, w.spot); root.looked = root.wallpaper } }
    property bool moving: false // one is being dragged

    MouseArea { // the bare desktop
        anchors.fill: parent
        enabled: !root.editing && (!root.gamebar || (root.barOpen && !root.compact))
        acceptedButtons: Qt.RightButton
        onClicked: e => root.gamebar ? root.offer(e.x, e.y) : Menus.open(root.menuScreen, e.x, e.y, "Desktop", () => root.deskRows(e.x / root.width, e.y / root.height))
    }
    property point destination: Qt.point(0.5, 0.45)
    property bool browsing: false
    onBarOpenChanged: if (!barOpen) browsing = false
    onCompactChanged: browsing = false
    function offer(px, py) {
        destination = Qt.point(Math.max(0.1, Math.min(0.9, px / width)), Math.max(0.18, Math.min(0.85, py / height)))
        browsing = true
        browser.item?.start()
    }
    function add(kind, point) {
        // Use an existing instance as a size estimate without running a
        // second copy of a plugin just to measure it.
        const items = boxes()
        const size = items.find(w => w.entry.kind === kind)?.box
        const r = Placement.find(room(), size?.width ?? 320, size?.height ?? 180,
            items.map(w => w.box), point.x * width, point.y * height, false)
        const x = r ? (r.x + r.width / 2) / width : point.x
        const y = r ? (r.y + r.height / 2) / height : point.y
        Widgets.run(["add", kind, x.toFixed(4), y.toFixed(4), screenName])
    }
    function deskRows(x, y) {
        return [
            { label: "Add a widget", glyph: "add_box", sub: Object.values(Widgets.types).filter(t => !t.broken).sort((a, b) => a.title.localeCompare(b.title)).map(t => ({ label: t.title, run: () => root.add(t.name, Qt.point(x, y)) })) },
            { label: "Arrange widgets", glyph: "dashboard_customize", run: () => Widgets.editing = true },
            { line: true },
            { label: "Next wallpaper", glyph: "wallpaper", run: () => Quickshell.execDetached(["den", "wall", "next"]) },
            { label: "Theme", glyph: "palette", sub: Theme.packs.filter(p => !p.auto).map(p => ({ label: p.title ?? p.name, checked: Theme.pack?.name === p.name, keep: true, run: () => Theme.use(p.name) })) },
            { label: "Themes and wallpapers", glyph: "photo_library", run: () => Ui.toggleThemes() },
            { line: true },
            { label: "Displays", glyph: "monitor", run: () => Quickshell.execDetached(["den", "open", "displays"]) },
            { label: "Den", glyph: "tune", run: () => Quickshell.execDetached(["den"]) }
        ]
    }
    function widgetRows(w, type, box, actions) {
        const design = type?.options?.find(o => o.kind === "choice" && ["design", "style", "shape"].includes(o.key))
        const now = Widgets.list.find(o => o.id === w.id) ?? w
        const put = (key, v) => () => Widgets.set(w.id, key, v)
        const tones = [["accent", "Accent", Theme.neon], ["second", "Second", Theme.peri], ["text", "Text", Theme.fg], ["amber", "Amber", Theme.amber], ["red", "Red", Theme.rose], ["green", "Green", Theme.mint], ["violet", "Violet", Theme.violet]]
        return [
            { label: "Settings", glyph: "tune", run: () => Menus.settings(root.menuScreen, w.id, box()) },
            ...actions,
            ...(design ? [{ label: design.title, glyph: "style", sub: design.of.map(o => ({ label: o[1], checked: (now.set?.[design.key] ?? design.default) === o[0], keep: true, run: put(design.key, o[0]) })) }] : []),
            { label: "Colour", glyph: "palette", sub: tones.map(t => ({ label: t[1], color: t[2], checked: now.tone === t[0], keep: true, run: put("tone", t[0]) })) },
            { label: "Behind it", glyph: "layers", sub: [["none", "Nothing"], ["glass", "Hologram"], ["solid", "Solid"]].map(b => ({ label: b[1], checked: now.back === b[0], keep: true, run: put("back", b[0]) })) },
            { label: "Size", glyph: "aspect_ratio", sub: [
                { label: "Smaller", glyph: "zoom_out", keep: true, run: () => Widgets.set(w.id, "scale", Math.max(0.3, (Widgets.list.find(o => o.id === w.id)?.scale ?? 1) / 1.12)) },
                { label: "Larger", glyph: "zoom_in", keep: true, run: () => Widgets.set(w.id, "scale", Math.min(4, (Widgets.list.find(o => o.id === w.id)?.scale ?? 1) * 1.12)) },
                { line: true }, { label: "Normal", glyph: "fit_screen", keep: true, run: put("scale", 1) }] },
            { label: "Tilt", glyph: "3d_rotation", sub: [[0, 0, "Flat"], [28, 0, "To the left"], [-28, 0, "To the right"], [0, 32, "Lying back"], [24, 24, "Like the videos"]].map(t => ({ label: t[2], checked: (now.tilt ?? 0) === t[0] && (now.lean ?? 0) === t[1], keep: true, run: () => { Widgets.set(w.id, "tilt", t[0]); Widgets.set(w.id, "lean", t[1]) } })) },
            ...(root.gamebar ? [
                { label: "Stay over the game", glyph: "keep", toggle: true, on: now.pin === true, keep: true, run: put("pin", now.pin !== true) },
                { label: "Clicks go through it", glyph: "mouse", toggle: true, on: now.through === true, keep: true, run: put("through", now.through !== true) }] : []),
            { label: "Show on", glyph: "monitor", sub: [{ label: "Game bar", checked: now.screen === "gamebar", keep: true, run: put("screen", "gamebar") }, { label: "Every screen", checked: !now.screen, keep: true, run: put("screen", "") }, ...Quickshell.screens.map(s => ({ label: s.name, checked: now.screen === s.name, keep: true, run: put("screen", s.name) }))] },
            ...(root.gamebar || now.locked ? [] : [{ label: "Find a place", glyph: "center_focus_strong", sub: [
                { label: "Where it is quiet", glyph: "spa", keep: true, run: () => root.seek(w.id, "quiet") }, { label: "Where much is going on", glyph: "auto_awesome", keep: true, run: () => root.seek(w.id, "busy") }, { line: true },
                ...[["free", "Stay where I put it"], ["quiet", "Quiet place on each wallpaper"], ["busy", "Lively place on each wallpaper"]].map(s => ({ label: s[1], checked: (now.spot ?? "free") === s[0], keep: true, run: () => { Widgets.set(w.id, "spot", s[0]); if (s[0] !== "free") root.seek(w.id, s[0]) } }))] }]),
            { label: "Lock position", glyph: "lock", toggle: true, on: now.locked === true, keep: true, run: put("locked", now.locked !== true) },
            { line: true },
            { label: "Duplicate", glyph: "content_copy", off: !type || !!type.broken, run: () => Widgets.run(["copy", w.id]) },
            { label: root.gamebar ? "Copy to desktop" : "Copy to Game Bar", glyph: root.gamebar ? "desktop_windows" : "sports_esports",
                off: !type || !!type.broken, run: () => Widgets.run(["copy", w.id, root.gamebar ? root.menuScreen : "gamebar"]) },
            ...(type?.own ? [{ label: "Reload plugin", glyph: "refresh", run: () => Widgets.refresh(type.name) }] : []),
            ...(root.gamebar ? [] : [{ label: "Arrange all", glyph: "dashboard_customize", run: () => { Widgets.editing = true; Widgets.picked = w.id } }]),
            { label: "Remove", glyph: "delete", danger: true, run: () => Widgets.run(["remove", w.id]) }
        ]
    }

    Rectangle { anchors.fill: parent; color: Theme.ink; opacity: root.editing ? 0.45 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.slow } } TapHandler { onTapped: Widgets.picked = "" } }
    Repeater { // lines to line up with
        model: root.editing || root.moving ? [0.25, 0.5, 0.75] : []
        Item {
            required property real modelData
            anchors.fill: parent
            Rectangle { x: parent.width * parent.modelData; width: 1; height: parent.height; color: Qt.alpha(Theme.neon, parent.modelData === 0.5 ? 0.35 : 0.13) }
            Rectangle { y: parent.height * parent.modelData; height: 1; width: parent.width; color: Qt.alpha(Theme.neon, parent.modelData === 0.5 ? 0.35 : 0.13) }
        }
    }

    Repeater {
        id: all
        model: ScriptModel { objectProp: "id"; values: Widgets.list.filter(w => root.gamebar ? w.screen === "gamebar" && !w.away : !w.screen || w.screen === root.screenName) }
        Item {
            id: one
            required property var modelData
            readonly property string wid: modelData.id
            readonly property var e: Widgets.list.find(w => w.id === wid) ?? modelData
            readonly property var type: Widgets.types[e.kind] ?? null
            readonly property bool picked: root.editing && Widgets.picked === wid
            readonly property bool interactivePin: e.pin && !e.through && load.status === Loader.Ready
            readonly property Region inputRegion: Region { item: one }
            function box() { return mapToItem(root, Qt.rect(0, 0, width, height)) }
            function settings() { Menus.settings(root.menuScreen, wid, box()) }
            readonly property real pad: e.back === "none" ? 0 : 22
            width: (load.item?.implicitWidth ?? 234) + pad * 2
            height: (load.item?.implicitHeight ?? 74) + pad * 2
            x: root.width * e.x - width / 2
            y: root.height * e.y - height / 2
            scale: e.scale
            transform: [
                Rotation { angle: one.e.turn; origin { x: one.width / 2; y: one.height / 2 } },
                Rotation { angle: one.e.lean ?? 0; axis { x: 1; y: 0; z: 0 } origin { x: one.width / 2; y: one.height / 2 } Behavior on angle { NumberAnimation { duration: Theme.slow * 2; easing.type: Easing.OutCubic } } },
                Rotation { angle: one.e.tilt ?? 0; axis { x: 0; y: 1; z: 0 } origin { x: one.width / 2; y: one.height / 2 } Behavior on angle { NumberAnimation { duration: Theme.slow * 2; easing.type: Easing.OutCubic } } }
            ]
            z: drag.pressed ? 2 : picked ? 1 : 0
            readonly property bool here: !root.gamebar || (root.barOpen && !root.compact) || e.pin === true
            visible: !back.gone || root.editing
            enabled: here && (!root.gamebar || root.barOpen || !e.through)
            opacity: e.opacity
            Behavior on scale { NumberAnimation { duration: Theme.fast } }

            Holo { id: back; anchors.fill: parent; visible: one.e.back !== "none"; open: 0; shown: Ui.awake && one.here && (load.status === Loader.Ready || root.editing || (!!load.problem && root.gamebar && root.barOpen && !root.compact)); body: one.e.back === "glass" ? 0.78 : 0.97; tone: load.item?.tone ?? Theme.neon; lit: drag.pressed ? 0.8 : over.hovered ? 0.35 : 0 }
            HoverHandler { id: over }
            Connections {
                target: root
                function onSeek(id, how) {
                    // A widget that is on every screen follows the first.
                    if (id !== one.wid || one.e.locked || !root.wallpaper || (!one.e.screen && root.screenName !== Quickshell.screens[0].name)) return
                    Widgets.run(["spot", id, (one.width * one.scale / root.width).toFixed(3), (one.height * one.scale / root.height).toFixed(3), root.wallpaper, how, JSON.stringify(root.taken(id))])
                }
            }
            Reveal {
                frame: back
                active: true
                WidgetHost {
                    id: load
                    active: one.here || !back.gone || root.editing
                    anchors.centerIn: parent
                    entry: one.e
                    still: (root.still && !root.editing) || !one.here
                    surface: root.gamebar ? "gamebar" : "desktop"
                    screenName: root.menuScreen
                    availableWidth: root.width
                    arranging: root.editing
                    barOpen: root.barOpen
                }
                Label {
                    anchors.centerIn: parent; width: 224; maximumLineCount: 3; wrapMode: Text.Wrap
                    visible: !!load.problem && (root.editing || root.barOpen)
                    text: load.problem; color: Theme.rose; track: 0
                }
            }

            Rectangle {
                radius: Style.between(0, 26)
                anchors.fill: parent; anchors.margins: -6
                visible: root.editing
                color: Qt.alpha(Theme.neon, one.picked || drag.pressed ? 0.07 : 0)
                border { width: 1.5 / one.scale; color: Qt.alpha(Theme.neon, one.picked || drag.containsMouse ? 0.9 : 0.35) }
            }
            MouseArea {
                id: drag
                anchors.fill: parent
                // Under the widget's own buttons, unless they are being arranged.
                z: root.editing ? 1 : -1
                readonly property bool free: !one.e.locked && (!root.gamebar || root.barOpen)
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                hoverEnabled: root.editing
                cursorShape: free ? pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor : Qt.ArrowCursor
                drag { target: free ? one : null; threshold: 4 }
                onPressed: if (root.editing) { root.forceActiveFocus(); Widgets.picked = one.wid }
                onPositionChanged: if (drag.drag.active) root.moving = true
                onClicked: e => {
                    if (e.button !== Qt.RightButton) return
                    const p = mapToItem(root, e.x, e.y)
                    Menus.open(root.menuScreen, p.x, p.y, one.type?.title ?? one.e.kind, () => root.widgetRows(one.e, one.type, () => one.box(), load.actionRows()))
                }
                function near(v) { for (const line of [0.25, 0.5, 0.75]) if (Math.abs(v - line) < 0.008) return line; return Math.max(0, Math.min(1, v)) }
                function keep() {
                    const cx = near((one.x + one.width / 2) / root.width), cy = near((one.y + one.height / 2) / root.height)
                    Widgets.place(one.wid, cx, cy, one.e.scale)
                    one.x = Qt.binding(() => root.width * one.e.x - one.width / 2)
                    one.y = Qt.binding(() => root.height * one.e.y - one.height / 2)
                }
                onCanceled: {
                    root.moving = false
                    one.x = Qt.binding(() => root.width * one.e.x - one.width / 2)
                    one.y = Qt.binding(() => root.height * one.e.y - one.height / 2)
                }
                onReleased: { if (root.moving && free) keep(); root.moving = false }
                onWheel: event => {
                    if ((!root.editing && !(event.modifiers & Qt.ControlModifier)) || (root.gamebar && !root.barOpen)) { event.accepted = false; return }
                    if (root.editing) Widgets.picked = one.wid
                    Widgets.set(one.wid, "scale", Math.max(0.3, Math.min(4, one.e.scale * (event.angleDelta.y > 0 ? 1.06 : 0.943))))
                }
            }
            Row { // in the game bar, what is needed most is at hand
                visible: back.near === 1 && root.gamebar && root.barOpen && (over.hovered || tips.hovered || one.e.pin === true)
                anchors { right: parent.right; bottom: parent.top; bottomMargin: 2 }
                spacing: 2
                HoverHandler { id: tips }
                Glyph { size: 14; symbol: "tune"; onClicked: one.settings() }
                Glyph { size: 14; symbol: "keep"; on: one.e.pin === true; tone: Theme.amber; onClicked: Widgets.set(one.wid, "pin", one.e.pin !== true) }
                Glyph { size: 14; visible: one.e.pin === true; symbol: "mouse"; on: one.e.through !== true; onClicked: Widgets.set(one.wid, "through", one.e.through !== true) }
                Glyph { size: 14; symbol: "close"; danger: true; onClicked: Widgets.set(one.wid, "away", true) }
            }
            Rectangle {
                radius: Style.between(0, 13)
                visible: one.picked
                z: 2
                anchors { horizontalCenter: parent.right; verticalCenter: parent.top }
                width: 26; height: 26; scale: 1 / one.scale
                color: Theme.ink; border { width: 1; color: Theme.rose }
                Label { anchors.centerIn: parent; text: "✕"; color: Theme.rose }
                TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: Widgets.run(["remove", one.wid]) }
            }
        }
    }

    Loader {
        id: arranger
        active: root.editing
        z: 4
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 26 }
        sourceComponent: Arrange {
            canvas: root
            onAdd: kind => root.add(kind, Qt.point(0.5, 0.45))
        }
    }
    Label {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 16 }
        z: 6
        visible: root.gamebar && root.barOpen && !!Widgets.problem
        color: Theme.rose; text: Widgets.problem
    }
    MouseArea {
        anchors.fill: parent
        z: 5; visible: root.browsing
        acceptedButtons: Qt.AllButtons
        onClicked: root.browsing = false
        Surface {
            anchors.centerIn: parent
            width: Math.min(root.width - 48, 844)
            height: (browser.item?.height ?? 0) + 80
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
            Title { x: 22; y: 19; text: "Add to Game Bar" }
            Glyph { anchors { right: parent.right; rightMargin: 18 } y: 14; symbol: "close"; onClicked: root.browsing = false }
            Loader {
                id: browser
                x: 22; y: 56; width: parent.width - 44
                active: root.browsing
                sourceComponent: Catalog {
                    limit: Math.min(450, root.height - 130)
                    screenName: "gamebar"
                    onAdd: kind => { root.add(kind, root.destination); root.browsing = false }
                    onDismiss: root.browsing = false
                }
            }
        }
    }
}
