import QtQuick
import QtQuick.Shapes
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    reads: true
    hears: keys.includes("sound")
    readonly property real a: (opt("size") ?? 104) / 2
    readonly property var keys: [1, 2, 3, 4, 5, 6, 7].map(i => opt("cell" + i)).filter(k => k && k !== "none")
    // Honeycomb: two rows, the second one half a cell to the right.
    readonly property int first: Math.ceil(keys.length / 2)
    implicitWidth: (Math.max(first, keys.length - first + 0.5)) * a * 1.80; implicitHeight: a * (keys.length > first ? 3.62 : 2)
    Repeater {
        model: root.keys
        Item {
            id: one
            required property string modelData
            required property int index
            readonly property bool low: index >= root.first
            readonly property real v: Readings.level(modelData)
            readonly property color ink: Readings.alarm(modelData) ? Theme.rose : root.tone
            property real open: 0
            NumberAnimation on open { from: 0; to: 1; duration: Settings.o.motion ? 420 + one.index * 130 : 0; easing.type: Easing.OutBack }
            width: root.a * 1.74; height: root.a * 2; scale: open
            x: ((low ? index - root.first : index) + (low ? 0.5 : 0)) * root.a * 1.80; y: low ? root.a * 1.60 : 0
            component Hex: Shape {
                id: h
                property real k: 1
                property color line: one.ink
                property color inside: "transparent"
                property real thick: 1
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: h.line; strokeWidth: h.thick; fillColor: h.inside; joinStyle: ShapePath.MiterJoin
                    PathPolyline { path: [0, 1, 2, 3, 4, 5, 0].map(i => Qt.point(one.width / 2 + root.a * h.k * 0.94 * Math.sin(i * Math.PI / 3), one.height / 2 - root.a * h.k * 0.94 * Math.cos(i * Math.PI / 3))) }
                }
            }
            Hex { inside: Qt.alpha(Theme.ink, 0.7); line: Qt.alpha(one.ink, 0.9); thick: 1.5 }
            Hex { k: 0.86; line: Qt.alpha(one.ink, 0.28) }
            Hex { k: 0.8 * Math.sqrt(Math.max(0.001, one.v)); line: "transparent"; inside: Qt.alpha(one.ink, 0.10 + 0.25 * one.v); Behavior on k { NumberAnimation { duration: 500 } } }
            Label { anchors.centerIn: parent; anchors.verticalCenterOffset: -Math.round(root.a * 0.1); text: Readings.show(one.modelData); font.pixelSize: Math.round(root.a * (text.length > 5 ? 0.23 : 0.4)); font.weight: Font.Light; track: 0; color: Theme.fg }
            Label { anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: Math.round(root.a * 0.36) } text: Readings.short_[one.modelData] ?? (Readings.names[one.modelData] ?? "").toUpperCase(); font.pixelSize: Math.round(Math.max(8, root.a * 0.16)); track: 1.5; color: one.ink }
        }
    }
}
