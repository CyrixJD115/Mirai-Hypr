import QtQuick

// A curve to draw, and under it the point that is meant, in numbers.
Column {
    id: root
    property var win
    property string command         // that takes what a hand does
    property var c                 // points, way, chosen, most
    property alias now: curve.now
    property alias names: curve.names
    property alias locked: curve.locked
    property alias curve: curve
    property var units: ["%", "%"]
    property var labels: ["", ""]
    readonly property var p: c.points[c.chosen] ?? [0, 0]
    width: parent?.width ?? 0
    /// Moving is only worth the latest of it; everything else counts, in its order.
    function edit(what) { if (what.move) win.latest(command, () => win.ask(command, what)); else win.ask(command, what) }
    LoadCurve {
        id: curve
        objectName: "curve"
        width: parent.width
        points: root.c.points; way: root.c.way; chosen: root.c.chosen; most: root.c.most
        onEdit: what => root.edit(what)
    }
    Fold {
        shown: !root.locked
        Item {
            readonly property bool wide: width > 560
            width: root.width; height: levels.height + 12 + (wide ? 0 : remove.height + 4)
            Column {
                id: levels
                y: 12
                width: parent.wide ? parent.width - remove.width - 18 : parent.width
                spacing: 4
                Level { objectName: "point x"; name: root.labels[0]; value: root.p[0]; says: v => v + " " + root.units[0]; onMoved: v => root.edit({ move: [root.c.chosen, [v, root.p[1]]] }) }
                Level { objectName: "point y"; name: root.labels[1]; value: root.p[1]; says: v => v + " " + root.units[1]; onMoved: v => root.edit({ move: [root.c.chosen, [root.p[0], v]] }) }
            }
            Press { id: remove; objectName: "remove point"; anchors.right: parent.right; y: parent.wide ? 12 + (levels.height - height) / 2 : 12 + levels.height + 4; glyph: "\u{F0A7A}"; words: "Remove point"; enabled: root.c.points.length > 1; onClicked: root.edit({ remove: root.c.chosen }) }
        }
    }
}
