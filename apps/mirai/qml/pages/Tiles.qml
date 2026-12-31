import QtQuick
import ".."

// Cards side by side, as part of the page's own scrolling: the grid is only as
// large as what is in sight and goes along, so cards further away do not exist.
// Tab leads to one card, the arrows go from there. A card is a Tap.
Item {
    id: root
    property alias model: grid.model
    property alias delegate: grid.delegate
    readonly property alias count: grid.count
    readonly property alias grid: grid
    property real wish: 262         // about how wide a card is
    property int least: 1           // side by side, however small the window
    property real gap: 14
    property real tall: 100         // a card
    property bool fill: false       // a few of them take all of the room
    readonly property int most: Math.floor((width + gap) / wish)
    readonly property int across: fill && count > 1 && count < 4 ? count : Math.max(least, most)
    readonly property real cell: (width + gap) / across
    /// How wide a card is.
    readonly property real card: cell - gap
    readonly property real needed: Math.ceil(count / across)
    property real lines: needed
    property bool settled: false
    Behavior on lines { enabled: root.settled && Look.motion; NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } }
    Component.onCompleted: Qt.callLater(() => { if (root) root.settled = true })
    width: parent?.width ?? 0
    implicitHeight: Math.max(0, lines * (tall + gap) - gap)
    height: implicitHeight

    // ---- where it is on the page, and what of it can be seen ----
    readonly property Flickable flick: { let p = parent; while (p && !(p instanceof Flickable)) p = p.parent; return p }
    readonly property real place: { let y = 0; for (let p = root; p && p !== flick?.contentItem; p = p.parent) y += p.y; return y }
    readonly property real spare: 260
    readonly property real from: flick ? Math.max(0, Math.min(height - grid.height, flick.contentY - place - spare)) : 0

    function see() {
        const y = grid.currentIndex < 0 ? -1 : place + Math.floor(grid.currentIndex / across) * (tall + gap);
        if (y >= 0 && grid.currentItem && (y < flick.contentY + 10 || y + tall > flick.contentY + flick.height - 10)) flick.reveal(grid.currentItem);
    }

    GridView {
        id: grid
        y: root.from
        width: root.width + root.gap
        height: Math.min(root.height + root.gap, (root.flick?.height ?? 1e4) + 2 * root.spare)
        contentY: originY + root.from
        interactive: false; cacheBuffer: 0
        cellWidth: root.cell; cellHeight: root.tall + root.gap
        keyNavigationEnabled: true
        highlightFollowsCurrentItem: false
        // The arrows may lead to a card that is out of sight. A press never moves the page.
        property bool led: false
        Keys.onPressed: event => { led = [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(event.key); event.accepted = false }
        onCurrentItemChanged: if (led && activeFocus && currentItem) { led = false; currentItem.forceActiveFocus(Qt.TabFocusReason); Qt.callLater(root.see) }
        component Go: NumberAnimation { properties: "x,y"; duration: Look.slow; easing.type: Easing.OutCubic }
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Look.slow } }
        remove: Transition { ParallelAnimation { NumberAnimation { property: "opacity"; to: 0; duration: Look.quick * 1.5 } NumberAnimation { property: "scale"; to: 0.94; duration: Look.quick * 1.5 } } }
        move: Transition { Go {} }
        displaced: Transition { Go {} NumberAnimation { property: "opacity"; to: 1; duration: Look.quick } }
    }
}
