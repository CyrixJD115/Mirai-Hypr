import QtQuick
import Rt

// Who and what this computer is, and how it is doing.
Item {
    id: root
    property var win
    readonly property var live: Rt.state.live
    readonly property var facts: Rt.state.facts
    implicitHeight: all.height
    function find(key) { return null }

    // ---- readings, only while somebody can see them ----

    readonly property bool used: win.active
    property var pending: null
    function watch(on) {
        if (on === !!pending) return;
        if (!on) { Rt.cancel(pending); pending = null; return }
        const mine = pending = Rt.call("live");
        const over = () => { if (pending === mine) pending = null };
        mine.then(over, over);
    }
    onUsedChanged: watch(used)
    Component.onCompleted: { to = values(); since = win.pulse.now; watch(used); Rt.call("facts").catch(() => {}) }
    Component.onDestruction: watch(false)

    // From one reading to the next, by the window's clock.
    property var from: []
    property var to: []
    property real since: 0
    readonly property real t: Look.motion ? win.pulse.now - since : 1e3
    readonly property real way: 1 - Math.pow(1 - Math.min(1, t / 0.9), 3)
    function values() { return live.rings.map(r => r.value) }
    function shown(i) { const a = from[i] ?? 0, b = to[i] ?? 0; return a + (b - a) * way }
    onLiveChanged: { const now = to.map((_, i) => shown(i)); from = now; to = values(); since = win.pulse.now }
    Binding { target: root.win; property: "charge"; value: root.shown(0); restoreMode: Binding.RestoreNone }

    Column {
        id: all
        width: Math.min(root.width, 572)

        Frame { // whose it is
            bare: true
            a: root.win.part(0)
            width: parent.width; height: head.height
            Column {
                id: head
                width: parent.width - (root.win.tight ? 150 : 0); spacing: 2
                Words { caps: true; text: "Profile"; color: Look.second; bottomPadding: 6 }
                Words { objectName: "user"; title: true; width: parent.width; text: root.facts.user; elide: Text.ElideRight; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 24; size: 54; font.weight: Font.Light }
                Words { width: parent.width; elide: Text.ElideRight; text: root.facts.host ? "@" + root.facts.host : ""; color: Look.accent; size: 15 }
            }
            DragHandler { target: null; onActiveChanged: if (active) root.Window.window.startSystemMove() }
        }
        Item { width: 1; height: 28 }

        Frame { // how full
            bare: true
            a: root.win.part(1)
            width: parent.width; height: rings.height
            Row {
                id: rings
                readonly property int many: root.live.rings.length
                readonly property real one: Math.min(116, (all.width - spacing * (many - 1)) / Math.max(1, many))
                spacing: all.width < 500 ? 12 : 22
                Repeater {
                    model: rings.many
                    Column {
                        id: gauge
                        required property int index
                        readonly property var r: root.live.rings[index] ?? ({ name: "", small: "", danger: false })
                        readonly property real value: root.shown(index)
                        spacing: 9
                        Accessible.role: Accessible.StaticText
                        Accessible.name: r.name + " " + Math.round((root.to[index] ?? 0) * 100) + "%, " + r.small
                        Ring {
                            objectName: "ring " + gauge.r.name
                            width: rings.one; height: width
                            value: gauge.value; danger: gauge.r.danger
                            Column {
                                anchors.centerIn: parent
                                Words { number: true; anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(gauge.value * 100); color: gauge.r.danger ? Look.danger : Look.fg; size: 27; font.weight: Font.Light }
                                Words { number: true; anchors.horizontalCenter: parent.horizontalCenter; text: gauge.r.small; color: Look.dim; size: rings.one < 108 ? 9 : 10 }
                            }
                        }
                        Words { anchors.horizontalCenter: parent.horizontalCenter; caps: true; text: gauge.r.name; color: Look.dim }
                    }
                }
            }
        }
        Item { width: 1; height: 26 }

        Row { // the last minute
            id: graphs
            width: parent.width; spacing: 14
            Repeater {
                model: root.live.graphs.length
                Frame {
                    id: graph
                    required property int index
                    readonly property var g: root.live.graphs[index]
                    a: root.win.part(2 + index)
                    width: (graphs.width - graphs.spacing) / 2; height: 108
                    Words { id: title; x: 16; y: 14; caps: true; text: graph.g.name; color: Look.dim }
                    Words { number: true; anchors { right: parent.right; rightMargin: 16; left: title.right; leftMargin: 8; baseline: title.baseline } horizontalAlignment: Text.AlignRight; elide: Text.ElideRight; text: graph.index ? graph.g.says : Math.round(root.shown(0) * 100) + " %"; size: graph.width < 270 ? 9 : 11 }
                    Trace {
                        objectName: "trace " + graph.g.name
                        x: 16; y: 38; width: parent.width - 32; height: 58
                        past: graph.g.past; steps: Math.min(8, root.live.steps); tone: graph.index ? Look.second : Look.accent
                        slide: Math.min(1, root.t * 1000 / root.live.every)
                    }
                }
            }
        }
        Item { width: 1; height: 24 }

        Repeater { // what it is
            readonly property var lines: root.facts.lines.length ? root.facts.lines.concat([["Up", root.live.up], ["Theme", Look.o.theme ?? ""]]) : []
            id: rows
            model: lines.length
            Fold {
                id: fold
                required property int index
                readonly property var row: rows.lines[index] ?? ["", ""]
                property bool here: false
                Component.onCompleted: here = true
                shown: here && row[1] !== ""
                Frame {
                    bare: true
                    a: root.win.part(4 + fold.index)
                    width: fold.width; height: 27
                    Words { id: name; anchors.verticalCenter: parent.verticalCenter; caps: true; text: fold.row[0]; color: Look.dim }
                    Rectangle {
                        x: 132; anchors.verticalCenter: parent.verticalCenter; height: 1
                        width: Math.max(0, value.x - 14 - x)
                        Behavior on width { enabled: Look.motion; NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } }
                        color: Look.fade(Look.line, 0.4)
                    }
                    Written { id: value; objectName: "fact " + fold.row[0]; width: Math.min(implicitWidth, parent.width - 160); x: parent.width - width; anchors.verticalCenter: parent.verticalCenter; text: fold.row[1]; elide: n >= full.length ? Text.ElideRight : Text.ElideNone }
                }
            }
        }
        Item { width: 1; height: 22 }
        Row { // what it wears
            spacing: 5
            opacity: Look.ramp(0.2, 0.9, root.win.part(14))
            Repeater { model: (Look.o.bits ?? []).length; Rectangle { required property int index; width: 30; height: 9; radius: Look.round(5); color: Look.o.bits[index] ?? "transparent" } }
        }
    }
}
