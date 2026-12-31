import QtQuick
import Quickshell
import qs.modules.common
import qs.core
import qs.parts
import qs.panel
import qs.panel.parts as Parts
import qs.modules.common.widgets

// What a part of one's own is made of: pieces to add, move, copy and set up.
// With the keyboard: Enter goes in here, the arrows from one to the next, with
// Alt they move it, Enter unfolds it.
Column {
    id: root
    required property var part
    readonly property string id: part?.id ?? ""
    readonly property var pieces: { const p = part?.set.pieces; return p?.length ? Array.from(p) : [] }
    spacing: 6
    bottomPadding: 6

    // Pieces have no names, but a row has to stay with its own through a move.
    property var keys: []
    property var known: []
    property string of: ""
    property int count: 0
    property string open: "" // unfolded
    onPiecesChanged: match()
    Component.onCompleted: match()
    function match() {
        const now = pieces.map(p => JSON.stringify(p))
        if (of !== id) { keys = []; known = []; of = id; open = "" }
        const same = keys.length === now.length && now.every((p, i) => p === known[i])
        if (same) return
        const left = keys.map((k, i) => ({ key: k, text: known[i], at: i })), out = now.map(() => "")
        const take = (i, l) => { if (l) { out[i] = l.key; left.splice(left.indexOf(l), 1) } }
        now.forEach((p, i) => take(i, left.find(l => l.at === i && l.text === p)))
        now.forEach((p, i) => { if (!out[i]) take(i, left.find(l => l.text === p)) })
        now.forEach((p, i) => { if (!out[i]) take(i, left.find(l => l.at === i) ?? (now.length === known.length ? left[0] : null)) })
        now.forEach((p, i) => { if (!out[i]) out[i] = "p" + (++count) })
        known = now
        keys = out
    }
    /// All of them anew: [[key, piece]].
    function write(list) {
        known = list.map(l => JSON.stringify(l[1]))
        keys = list.map(l => l[0])
        const all = list.map(l => l[1])
        Panels.change("Pieces", l => { const at = Panels.where(l, id); if (!at) return false; const set = at[0].parts[at[1]].set; if (all.length) set.pieces = all; else delete set.pieces })
    }
    function list() { return keys.map((k, i) => [k, pieces[i]]) }
    function add(kind) {
        if (pieces.length >= 24) return Panels.complain("A part can have 24 pieces.")
        const all = list(), key = "p" + (++count), i = keys.indexOf(open)
        all.splice(i < 0 ? all.length : i + 1, 0, [key, { kind: kind }])
        write(all)
        open = key
        focusOn.key = key; focusOn.restart()
    }
    function copy(key) {
        if (pieces.length >= 24) return Panels.complain("A part can have 24 pieces.")
        const all = list(), i = keys.indexOf(key)
        if (i < 0) return
        const fresh = "p" + (++count)
        all.splice(i + 1, 0, [fresh, JSON.parse(JSON.stringify(all[i][1]))])
        write(all)
        focusOn.key = fresh; focusOn.restart()
    }
    function drop(key) {
        const all = list(), i = keys.indexOf(key)
        if (i < 0) return
        all.splice(i, 1)
        if (open === key) open = ""
        write(all)
        const next = (all[i] ?? all[i - 1])?.[0]
        if (next) { focusOn.key = next; focusOn.restart() } else Edit.leaveField()
    }
    function move(key, to) {
        const all = list(), i = keys.indexOf(key)
        if (i < 0 || to < 0 || to >= all.length || to === i) return
        all.splice(to, 0, all.splice(i, 1)[0])
        write(all)
    }
    function put(key, name, value) {
        const all = list(), i = keys.indexOf(key)
        if (i < 0) return
        const p = Object.assign({}, all[i][1]), usual = Own.pieceDefaults[p.kind]?.[name]
        if (value === usual) delete p[name]; else p[name] = value
        all[i] = [key, p]
        write(all)
    }
    function row(key) { for (let i = 0; i < rows.count; i++) if (rows.itemAt(i)?.key === key) return rows.itemAt(i); return null }
    function enter() { const r = row(open) ?? row(keys[0]); if (r) r.forceActiveFocus() }
    Timer { id: focusOn; property string key: ""; interval: 30; onTriggered: root.row(key)?.forceActiveFocus() }
    Connections { target: Edit; function onEnterCard() { root.enter() } }
    signal reveal(Item item)

    Loader { // somebody else's, that waits
        width: parent.width
        active: !!root.part && String(root.part.set.from ?? "") !== "" && root.part.set.allowed !== true && Own.commands(root.part.set).length > 0
        visible: active
        sourceComponent: Parts.OwnConsent { width: root.width; part: root.part; brief: true }
    }

    Item {
        id: stage
        width: parent.width
        // Where each belongs; while one is dragged, as if it lay where it is held.
        readonly property var order: {
            if (!held) return root.keys
            const all = root.keys.filter(k => k !== held)
            all.splice(Math.min(over, all.length), 0, held)
            return all
        }
        property string held: ""
        // They slide when one changes places, and just follow while one unfolds.
        property bool shifting: false
        onOrderChanged: { shifting = true; calm.restart() }
        Timer { id: calm; interval: Theme.slow + 60; onTriggered: stage.shifting = false }
        property int over: 0
        readonly property var tops: { const m = {}; let y = 0; for (const k of order) { m[k] = y; y += (root.keys, rows.count, root.row(k)?.height ?? 40) + 4 } m[""] = y; return m }
        height: Math.max(0, tops[""] - (root.keys.length ? 4 : 0))
        Behavior on height { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
        Repeater {
            id: rows
            model: ScriptModel { values: root.keys }
            Rectangle {
                id: one
                radius: Style.between(0, 11)
                required property string modelData
                required property int index
                readonly property string key: modelData
                objectName: "piece:" + root.keys.indexOf(key)
                readonly property var it: root.pieces[root.keys.indexOf(key)] ?? {}
                readonly property var about: Own.pieceKinds[it.kind] ?? null
                readonly property bool open: root.open === key
                readonly property bool held: stage.held === key
                readonly property var usual: Own.pieceDefaults[it.kind] ?? ({})
                function value(k) { return it[k] ?? usual[k] }
                readonly property string trouble: { for (const k of ["words", "value", "file", "if", "alarm"]) if (value(k) !== undefined) { const t = Own.trouble(root.part, k, value(k)); if (t) return t } return about ? "" : "Unknown kind" }
                activeFocusOnTab: false
                width: stage.width
                property real unfolded: open ? 1 : 0
                Behavior on unfolded { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                height: 40 + unfolded * (more.item ? more.item.height + 10 : 0)
                clip: true
                z: held ? 2 : 0
                property bool settled: false
                property real pulled: 0
                y: held ? pulled : stage.tops[key] ?? 0
                Behavior on y { enabled: one.settled && stage.shifting && !one.held; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                opacity: 0
                Component.onCompleted: { opacity = 1; Qt.callLater(() => { if (one) one.settled = true }) }
                Behavior on opacity { NumberAnimation { duration: Theme.slow } }
                color: Qt.alpha(Theme.neon, held ? 0.2 : activeFocus ? 0.12 : open ? 0.06 : head.containsMouse ? 0.08 : 0.03)
                border { width: 1; color: Qt.alpha(activeFocus || held ? Theme.amber : Theme.neon, activeFocus || held ? 0.9 : open ? 0.5 : 0.2) }
                Behavior on color { ColorAnimation { duration: Theme.fast } }
                Accessible.role: Accessible.ListItem
                Accessible.name: about?.title ?? "Piece"
                onActiveFocusChanged: if (activeFocus) root.reveal(one)

                Keys.onPressed: e => {
                    const i = root.keys.indexOf(key), alt = e.modifiers & (Qt.AltModifier | Qt.ControlModifier)
                    e.accepted = true
                    // A field in it leaves over what it has no use for.
                    if (!activeFocus) { if (e.key === Qt.Key_Escape) forceActiveFocus(); else e.accepted = false; return }
                    if (e.key === Qt.Key_Up || e.key === Qt.Key_Down) {
                        const to = i + (e.key === Qt.Key_Up ? -1 : 1)
                        if (alt) { root.move(key, to); focusOn.key = key; focusOn.restart() }
                        else root.row(root.keys[to])?.forceActiveFocus()
                    } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) root.open = open ? "" : key
                    else if (e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) root.drop(key)
                    else if (e.key === Qt.Key_D && e.modifiers & Qt.ControlModifier) root.copy(key)
                    else if (e.key === Qt.Key_Escape) { if (open) root.open = ""; else Edit.leaveField() }
                    else e.accepted = false
                }

                MouseArea {
                    id: head
                    width: parent.width; height: 40
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: one.held ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                    property real from: 0
                    property bool moved: false
                    onPressed: e => { from = e.y; moved = false; one.forceActiveFocus() }
                    onPositionChanged: e => {
                        if (!pressed) return
                        if (!moved && Math.abs(e.y - from) < 6) return
                        if (!moved) { moved = true; one.pulled = one.y; stage.over = root.keys.indexOf(one.key); stage.held = one.key }
                        if (stage.held !== one.key) return // Esc
                        one.pulled = Math.max(-10, Math.min(stage.tops[""] - 30, one.pulled + e.y - from))
                        // Among the others: before the first whose middle is below.
                        let n = 0, y = 0
                        for (const k of root.keys) { if (k === one.key) continue; const h = (root.row(k)?.height ?? 40) + 4; if (y + h / 2 < one.pulled + 20) n++; y += h }
                        stage.over = n
                    }
                    onReleased: if (moved) { const to = stage.over, mine = stage.held === one.key; stage.held = ""; if (mine) root.move(one.key, to) }
                    onCanceled: stage.held = ""
                    onClicked: if (!moved) { Sounds.play("press"); root.open = one.open ? "" : one.key }
                }
                MaterialSymbol { x: 6; y: 12; text: "drag_indicator"; iconSize: 16; color: head.containsMouse ? Theme.neon : Theme.dim }
                MaterialSymbol { x: 26; y: 10; text: ["icon", "button"].includes(one.it.kind) && one.value("symbol") ? one.value("symbol") : one.about?.symbol ?? "help"; iconSize: 20; color: one.trouble ? Theme.rose : Theme.neon }
                Label { x: 54; y: 4; width: parent.width - x - tools.width - 8; height: 17; text: one.about?.title ?? String(one.it.kind); color: Theme.fg; font.pixelSize: 12; track: 0.2 }
                Label { x: 54; y: 21; width: parent.width - x - tools.width - 8; height: 14; font.pixelSize: 10; track: 0.1; color: one.trouble ? Theme.rose : Theme.dim
                    text: one.trouble || [one.value("words") ?? one.value("value") ?? one.value("file") ?? one.value("symbol") ?? "", one.value("run") ?? "", one.value("if") ? "only while " + one.value("if") : ""].filter(Boolean).join(" · ") }
                Row {
                    id: tools
                    anchors { right: parent.right; rightMargin: 3 }
                    y: 4
                    Glyph { objectName: "piece-copy"; implicitWidth: 32; implicitHeight: 32; symbol: "content_copy"; size: 15; onClicked: root.copy(one.key) }
                    Glyph { objectName: "piece-drop"; implicitWidth: 32; implicitHeight: 32; symbol: "delete"; size: 15; danger: true; onClicked: root.drop(one.key) }
                }
                Loader {
                    id: more
                    x: 14; y: 42; width: parent.width - 24
                    active: one.unfolded > 0
                    sourceComponent: Column {
                        width: more.width
                        Repeater {
                            model: [...(one.about?.options ?? []), ...(Panels.catalog.piece ?? [])]
                            Column {
                                id: field
                                required property var modelData
                                width: parent.width
                                readonly property string key: modelData.key
                                readonly property bool names: ["words", "value", "if", "alarm"].includes(key)
                                readonly property string trouble: names || key === "file" ? Own.trouble(root.part, key, one.value(key)) : ""
                                property bool asked: false
                                OptionRow { width: parent.width; about: field.modelData; value: one.value(field.key); onChanged: v => root.put(one.key, field.key, v) }
                                Item {
                                    visible: field.names
                                    width: parent.width; height: visible ? 24 : 0
                                    Label { x: 12; height: parent.height; width: parent.width - 100; text: field.trouble; color: Theme.rose; track: 0.1; font.pixelSize: 10 }
                                    TextButton { anchors.right: parent.right; height: 24; pad: 4; size: 9; text: field.asked ? "Less" : "Values"; onClicked: field.asked = !field.asked }
                                }
                                Item {
                                    x: 12; width: parent.width - 12
                                    height: field.asked ? chips.height + 6 : 0
                                    visible: height > 0; clip: true
                                    Behavior on height { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                                    Flow {
                                        id: chips
                                        width: parent.width; spacing: 4
                                        Repeater {
                                            model: !field.asked ? [] : [["out", "What the command prints"], ...Own.options(root.part).map(o => [o.key, o.title]), ...Object.entries(Own.sources)]
                                            Rectangle {
                                                radius: Style.between(0, 8)
                                                required property var modelData
                                                width: Math.min(chips.width, word.implicitWidth + 14); height: 24
                                                color: Qt.alpha(Theme.neon, chip.containsMouse ? 0.14 : 0.03)
                                                border { width: 1; color: Qt.alpha(Theme.neon, 0.25) }
                                                Label { id: word; anchors.centerIn: parent; width: Math.min(implicitWidth, chips.width - 12); text: parent.modelData[1]; track: 0.1; font.pixelSize: 10; color: Theme.fg }
                                                MouseArea { id: chip; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        const n = parent.modelData[0], now = String(one.value(field.key))
                                                        Sounds.play("press")
                                                        root.put(one.key, field.key, field.key === "words" ? (now ? now + " " : "") + `{${n}}` : field.key === "value" ? n : now.trim() ? now.trim() + ` and ${n} > 0` : `${n} > 0`)
                                                        field.asked = false
                                                    } }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Flow { // more of them
        width: parent.width
        spacing: 5
        Repeater {
            model: Panels.catalog.pieces ?? []
            Rectangle {
                id: kind
                radius: Style.between(0, 9)
                required property var modelData
                objectName: "add-piece:" + modelData.name
                width: name.implicitWidth + 38; height: 30
                color: Qt.alpha(Theme.neon, make.pressed ? 0.2 : make.containsMouse ? 0.12 : 0.03)
                border { width: 1; color: Qt.alpha(Theme.neon, make.containsMouse ? 0.7 : 0.25) }
                Behavior on color { ColorAnimation { duration: Theme.fast } }
                MaterialSymbol { x: 8; anchors.verticalCenter: parent.verticalCenter; text: kind.modelData.symbol; iconSize: 16; color: Theme.neon }
                Label { id: name; x: 28; height: parent.height; text: kind.modelData.title; color: Theme.fg; track: 0.3 }
                MouseArea { id: make; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: Sounds.play("hover"); onClicked: { Sounds.play("on"); root.add(kind.modelData.name) } }
            }
        }
    }

    Item { // keep it under a name
        id: keep
        visible: root.pieces.length > 0
        width: parent.width; height: 58
        property string done: ""
        function go() { const t = title.text.trim(); if (!t) return title.forceActiveFocus(); done = ""; Own.keep(root.id, t); title.clear(); Edit.leaveField() }
        Connections { target: Own; function onKept(id, name) { if (id === root.id) { keep.done = "Kept as " + name; gone.restart() } } }
        Timer { id: gone; interval: 5000; onTriggered: keep.done = "" }
        Label { y: 6; height: 18; width: parent.width; text: keep.done || "Save as a part of my own"; color: keep.done ? Theme.mint : Theme.dim; track: 0.3 }
        Rectangle {
            radius: Style.between(0, 9)
            y: 26; width: parent.width - 66; height: 30
            color: Qt.alpha(Theme.neon, title.activeFocus ? 0.09 : 0.03)
            border { width: 1; color: Qt.alpha(Theme.neon, title.activeFocus ? 0.85 : 0.25) }
            TextInput {
                id: title
                objectName: "own-name"
                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true; maximumLength: 60
                color: Theme.fg; font { family: Appearance.font.family.main; pixelSize: 12 }
                Label { anchors.fill: parent; visible: !title.text; text: "Its name"; track: 0.2 }
                Keys.onReturnPressed: keep.go()
            }
        }
        TextButton { objectName: "own-save"; anchors.right: parent.right; y: 26; height: 30; text: "Save"; on: title.text.trim() !== ""; onClicked: keep.go() }
    }
}
