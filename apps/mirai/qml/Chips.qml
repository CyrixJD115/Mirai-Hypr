import QtQuick
import Rt

// The parts in their order. A list, so that each stays itself while it moves.
GridView {
    id: root
    property var page
    readonly property int across: Math.max(1, Math.floor(width / 152))
    property int from: -1
    property int to: -1
    height: contentHeight
    interactive: false
    cellWidth: width / across; cellHeight: 42
    model: Rt.lists.chips
    component Go: NumberAnimation { properties: "x,y"; duration: Look.slow; easing.type: Easing.OutCubic }
    move: Transition { Go {} }
    displaced: Transition { Go {} }
    moveDisplaced: Transition { Go {} }
    Behavior on height { NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } }
    function step(key, at) { if (at >= 0 && at < count) page.win.panel({ do: "move", id: key, panel: page.home.key, place: at }) }
    delegate: Item {
        id: cell
        required property int index
        required property string key
        required property string sort
        readonly property var kind: root.page.kind(sort)
        readonly property bool on: root.page.o.picked === key
        width: root.cellWidth; height: root.cellHeight
        z: drag.active ? 5 : 1
        Rectangle { // where it would go
            readonly property bool here: root.to === cell.index && root.from !== root.to
            x: root.to > root.from ? cell.width - 5 : -4
            y: 2; width: 2; height: cell.height - 10
            color: Look.accent
            opacity: here ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Look.quick } }
        }
        Tap {
            id: chip
            objectName: "chip " + cell.key
            width: cell.width - 8; height: cell.height - 6
            Accessible.name: cell.kind.title
            onClicked: { forceActiveFocus(Qt.MouseFocusReason); root.page.pick(cell.key) }
            Keys.onPressed: event => {
                if (event.modifiers & Qt.AltModifier && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) { root.step(cell.key, cell.index + (event.key === Qt.Key_Left ? -1 : 1)); event.accepted = true }
                else if (event.key === Qt.Key_Delete) { root.page.win.remove(cell.key); event.accepted = true }
            }
            transform: Translate { x: drag.active ? drag.activeTranslation.x : 0; y: drag.active ? drag.activeTranslation.y : 0 }
            DragHandler {
                id: drag
                target: null
                onActiveChanged: {
                    if (active) { root.from = root.to = cell.index; return }
                    const to = root.to, from = root.from;
                    root.from = root.to = -1;
                    if (to >= 0 && to !== from) root.step(cell.key, to);
                }
                onActiveTranslationChanged: {
                    if (!active) return;
                    const at = cell.mapToItem(root.contentItem, chip.width / 2 + activeTranslation.x, chip.height / 2 + activeTranslation.y);
                    const column = Math.max(0, Math.min(root.across - 1, Math.floor(at.x / root.cellWidth))), row = Math.max(0, Math.floor(at.y / root.cellHeight));
                    root.to = Math.min(root.count - 1, row * root.across + column);
                }
            }
            Rectangle {
                anchors.fill: parent
                radius: Look.round(10)
                color: Look.fade(drag.active ? Look.mix(Look.bg, Look.accent, 0.2) : Look.accent, drag.active ? 0.95 : cell.on ? 0.16 : chip.hot ? 0.08 : 0.03)
                border { width: 1; color: Look.fade(cell.on || drag.active ? Look.accent : Look.line, cell.on || drag.active ? 0.7 : chip.activeFocus ? 1 : 0.45) }
                Behavior on color { ColorAnimation { duration: Look.quick } }
                Behavior on border.color { ColorAnimation { duration: Look.quick } }
            }
            Row {
                x: 10; spacing: 9; anchors.verticalCenter: parent.verticalCenter
                Text { text: cell.kind.symbol; color: cell.on ? Look.accent : Look.dim; font { family: Look.symbols; pixelSize: 18 } anchors.verticalCenter: parent.verticalCenter }
                Words { width: Math.min(implicitWidth, chip.width - 46); elide: Text.ElideRight; text: cell.kind.title; font.pixelSize: 12; color: cell.on ? Look.accent : Look.fg; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
}
