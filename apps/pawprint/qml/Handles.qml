import QtQuick
import "../den"

// Eight handles round a rectangle. Where they are pulled to is told in `room`, so
// the rectangle may be somewhere else than this item.
Item {
    id: root
    property Item room
    property string title: ""
    property string held: ""
    signal pressed(string name, real x, real y, int mods)
    signal pulled(string name, real x, real y, int mods)
    signal released()
    Repeater {
        model: ["nw", "n", "ne", "e", "se", "s", "sw", "w"]
        Item {
            id: grip
            required property string modelData
            objectName: root.title + modelData
            x: (modelData.includes("w") ? 0 : modelData.includes("e") ? root.width : root.width / 2) - 11
            y: (modelData.includes("n") ? 0 : modelData.includes("s") ? root.height : root.height / 2) - 11
            width: 22; height: 22
            visible: modelData.length === 2 || (/[ns]/.test(modelData) ? root.width : root.height) > 60
            Rectangle {
                anchors.centerIn: parent
                width: 9; height: 9; radius: Look.round(5)
                color: pull.containsMouse || pull.pressed ? Look.accent : Look.ink
                border { width: 1.5; color: Look.accent }
                scale: pull.containsMouse || pull.pressed ? 1.4 : 1
                Behavior on scale { enabled: Look.motion; Lively {} }
            }
            MouseArea {
                id: pull
                anchors.fill: parent
                hoverEnabled: true; preventStealing: true
                cursorShape: ({ nw: Qt.SizeFDiagCursor, se: Qt.SizeFDiagCursor, ne: Qt.SizeBDiagCursor, sw: Qt.SizeBDiagCursor, n: Qt.SizeVerCursor, s: Qt.SizeVerCursor, e: Qt.SizeHorCursor, w: Qt.SizeHorCursor })[grip.modelData]
                function there(m) { return mapToItem(root.room, m.x, m.y) }
                onPressed: m => { const q = there(m); root.held = grip.modelData; root.pressed(grip.modelData, q.x, q.y, m.modifiers) }
                onPositionChanged: m => { if (pressed) { const q = there(m); root.pulled(grip.modelData, q.x, q.y, m.modifiers) } }
                onReleased: { root.held = ""; root.released() }
                onCanceled: { root.held = ""; root.released() }
            }
        }
    }
}
