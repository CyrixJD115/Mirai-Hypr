import QtQuick
import qs.core
import qs.parts
import qs.panel

// Along the inner edge of the edited panel: its two ends set how long it is,
// and the bar between them how thick, or where along the edge it sits.
Item {
    id: root
    required property string screenName
    property bool shown: false
    readonly property var frame: Edit.frames[Panels.editPanel + "@" + screenName] ?? null
    readonly property var host: frame?.host ?? null
    readonly property string edge: host?.edge ?? "top"
    readonly property bool tall: edge === "left" || edge === "right"
    readonly property bool far: edge === "right" || edge === "bottom"
    readonly property real deep: 32
    property rect box: Qt.rect(0, 0, 100, 40)
    Binding { target: root; property: "box"; when: !!root.frame; value: root.frame?.box ?? Qt.rect(0, 0, 100, 40); restoreMode: Binding.RestoreNone }
    readonly property real all: host?.span ?? 1000 // of its window: others may take some of the edge
    readonly property real base: { const o = host?.toScreen(0, 0); return o ? (tall ? o.y : o.x) : 0 }
    readonly property real begin: tall ? box.y : box.x
    readonly property real long: tall ? box.height : box.width
    x: tall ? (far ? box.x - deep : box.x + box.width) : begin
    y: tall ? begin : far ? box.y - deep : box.y + box.height
    width: tall ? deep : long
    height: tall ? long : deep
    opacity: shown && !host?.inner ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Theme.slow } }

    function set(key, v) { if (host.opt(key) !== v) Panels.setPanel(host.pid, key, v) }
    function limit(v, a, b) { return Math.max(a, Math.min(b, v)) }
    property string said: ""

    Item { // drawn lying down, whatever way the panel goes
        anchors.centerIn: parent
        width: root.long; height: root.deep
        rotation: root.edge === "bottom" ? 180 : root.edge === "left" ? -90 : root.edge === "right" ? 90 : 0
        Rectangle { width: parent.width; height: 1; color: Qt.alpha(Theme.amber, 0.7) }
        Repeater { // every twentieth of the screen
            model: 21
            Rectangle {
                required property int index
                readonly property real at: root.base + root.all * index / 20 - root.begin
                visible: at > 2 && at < root.long - 2
                // Turned round, the first of them is at the other end.
                x: Math.min(root.long - 1, root.edge === "bottom" || root.edge === "left" ? root.long - at : at)
                width: 1; height: index % 5 === 0 ? 12 : 6; color: Qt.alpha(Theme.amber, index % 5 === 0 ? 0.8 : 0.4)
            }
        }
    }

    component End: Item {
        id: end
        objectName: last ? "end" : "start"
        property bool last: false
        width: root.tall ? root.deep : 36; height: root.tall ? 36 : root.deep
        x: root.tall ? 0 : last ? root.width - width : 0
        y: root.tall ? (last ? root.height - height : 0) : 0
        Rectangle {
            property real big: pull.containsMouse || pull.pressed ? 1 : 0
            width: root.tall ? 22 + 6 * big : 6; height: root.tall ? 6 : 22 + 6 * big
            x: root.tall ? (root.far ? parent.width - width : 0) : end.last ? parent.width - width : 0
            y: root.tall ? (end.last ? parent.height - height : 0) : root.far ? parent.height - height : 0
            color: Theme.amber
            Behavior on big { NumberAnimation { duration: Theme.fast } }
        }
        MouseArea {
            id: pull
            anchors.fill: parent
            hoverEnabled: true; preventStealing: true
            cursorShape: root.tall ? Qt.SizeVerCursor : Qt.SizeHorCursor
            property real off: 0 // from the pointer to the very end
            property var was: null
            function along(e) { const p = mapToItem(root.parent, e.x, e.y); return root.tall ? p.y : p.x }
            onPressed: e => {
                was = { from: root.begin, to: root.begin + root.long, shift: root.host.opt("shift"), align: root.host.opt("align"), fill: root.host.opt("fit") === "fill" }
                off = (end.last ? was.to : was.from) - along(e)
            }
            onPositionChanged: e => {
                if (!pressed || !was) return
                // One in the middle grows both ways. Else the other end stays where it is.
                const at = along(e) + off, centre = was.align === "center"
                const length = centre ? (end.last ? 1 : -1) * 2 * (at - (was.from + was.to) / 2) : end.last ? at - was.from : was.to - at
                const part = Math.round(root.limit(length / root.all * 100, 10, 100))
                if (!centre && !was.fill && part < 100 && end.last !== (was.align === "start")) {
                    const more = part / 100 * root.all - (was.to - was.from)
                    root.set("shift", Math.round(root.limit(was.shift + (end.last ? more : -more), -800, 800)))
                }
                root.set("fit", part >= 100 ? "fill" : "custom")
                if (part < 100) root.set("length", part)
                root.said = part + " %"
            }
            onReleased: root.said = ""
            onCanceled: root.said = ""
        }
    }
    MouseArea {
        id: across
        objectName: "across"
        anchors { fill: parent; margins: root.tall ? 0 : 36; leftMargin: root.tall ? 0 : 36; rightMargin: root.tall ? 0 : 36; topMargin: root.tall ? 36 : 0; bottomMargin: root.tall ? 36 : 0 }
        hoverEnabled: true; preventStealing: true
        cursorShape: way === "shift" || !way && pressed ? Qt.SizeAllCursor : root.tall ? Qt.SizeHorCursor : Qt.SizeVerCursor
        property string way: ""
        property point from
        property real was: 0
        onPressed: e => { way = ""; from = mapToItem(root.parent, e.x, e.y) }
        onPositionChanged: e => {
            if (!pressed) return
            const p = mapToItem(root.parent, e.x, e.y)
            const along = root.tall ? p.y - from.y : p.x - from.x, deep = (root.tall ? p.x - from.x : p.y - from.y) * (root.far ? -1 : 1)
            if (!way) {
                if (Math.max(Math.abs(along), Math.abs(deep)) < 6) return
                way = Math.abs(along) > Math.abs(deep) && root.host.opt("fit") !== "fill" ? "shift" : "thick"
                was = root.host.opt(way)
            }
            const v = way === "shift" ? root.limit(Math.round((was + along) / 2) * 2, -800, 800) : root.limit(Math.round((was + deep) / 2) * 2, 24, 128)
            root.set(way, v)
            root.said = v + " px"
        }
        onReleased: { way = ""; root.said = "" }
        onCanceled: { way = ""; root.said = "" }
    }
    Rectangle { // what to take for the thickness
        anchors { horizontalCenter: root.tall ? undefined : parent.horizontalCenter; verticalCenter: root.tall ? parent.verticalCenter : undefined }
        property real big: across.containsMouse || across.pressed ? 1 : 0
        Behavior on big { NumberAnimation { duration: Theme.fast } }
        visible: root.long > 140
        width: root.tall ? 5 : 44 + 20 * big; height: root.tall ? 44 + 20 * big : 5
        x: root.tall ? (root.far ? parent.width - width - 3 : 3) : 0
        y: root.tall ? 0 : root.far ? parent.height - height - 3 : 3
        color: Qt.alpha(Theme.amber, 0.55 + 0.45 * big)
    }
    End {}
    End { last: true }
    Rectangle {
        radius: Style.between(0, 8)
        anchors.centerIn: parent
        opacity: root.said ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        width: 66; height: 24
        color: Theme.ink
        border { width: 1; color: Theme.amber }
        Label { id: words; anchors.centerIn: parent; color: Theme.amber; font.pixelSize: 12 }
        Connections { target: root; function onSaidChanged() { if (root.said) words.text = root.said } }
    }
}
