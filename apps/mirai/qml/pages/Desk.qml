import QtQuick
import Rt
import ".."

// The screens as they stand on the desk, to scale, to be dragged. While one is
// in the hand the others go to where they would stand, and an outline shows
// where it would land.
Item {
    id: root
    property var win
    readonly property var o: Rt.state.displays ?? ({ all: [], picked: "" })
    readonly property var all: o.all ?? []
    /// While a try runs nothing is moved.
    property bool fixed: false
    property string held: ""
    /// Where all of them would stand, in the order of `all`.
    property var land: null
    property point hand
    function own(s) { return s.on && !s.mirror }

    // The scale stays while something is in the hand.
    property var box: ({ x: 0, y: 0, w: 1920, h: 1080 })
    function fit() {
        const s = all.filter(own);
        if (held || !s.length) return;
        const x = Math.min(...s.map(m => m.x)), y = Math.min(...s.map(m => m.y));
        box = { x: x, y: y, w: Math.max(...s.map(m => m.x + m.w)) - x, h: Math.max(...s.map(m => m.y + m.h)) - y };
    }
    onAllChanged: { land = null; fit() }
    Component.onCompleted: fit()
    implicitHeight: Math.max(170, Math.min(270, width * 0.4))
    readonly property real scale_: Math.min((width - 60) / box.w, (height - 50) / box.h, 0.14)
    function px(x) { return (width - box.w * scale_) / 2 + (x - box.x) * scale_ }
    function py(y) { return (height - box.h * scale_) / 2 + (y - box.y) * scale_ }
    function look(i) {
        const m = all[i];
        win.latest("land", () => Rt.call("displays.land", [m.name, Math.round(m.x + hand.x / scale_), Math.round(m.y + hand.y / scale_)]).then(spots => { if (root.held === m.name) root.land = spots }));
    }
    function drop(i) {
        const m = all[i], x = Math.round(m.x + hand.x / scale_), y = Math.round(m.y + hand.y / scale_);
        // It goes from the hand to its place, and the scale follows.
        win.latest("land", () => Rt.call("displays.move", [m.name, x, y]).then(() => { root.held = ""; root.land = null; root.fit() }, e => { root.held = ""; root.land = null; root.win.say(e.message, true) }));
    }

    component Go: NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic }
    Rectangle { // where it would land
        readonly property int i: root.all.findIndex(s => s.name === root.held)
        readonly property var spot: i >= 0 ? root.land?.[i] ?? null : null
        property var last: spot ?? { x: 0, y: 0 }
        onSpotChanged: if (spot) last = spot
        readonly property var me: root.all[i] ?? { w: 0, h: 0 }
        x: root.px(last.x) + 3; y: root.py(last.y) + 3
        width: me.w * root.scale_ - 6; height: me.h * root.scale_ - 6
        radius: Look.round(9)
        color: Look.fade(Look.accent, 0.05)
        border { width: 1; color: Look.fade(Look.accent, 0.55) }
        opacity: spot ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Look.quick } }
        Behavior on x { enabled: root.held !== ""; Go {} }
        Behavior on y { enabled: root.held !== ""; Go {} }
    }
    Repeater {
        model: root.all.length
        Tap {
            id: tile
            required property int index
            readonly property var me: root.all[index] ?? ({ name: "", x: 0, y: 0, w: 1, h: 1, on: false, mirror: "", words: "", rate: "", wall: "" })
            readonly property bool here: root.own(me)
            readonly property bool on: root.o.picked === me.name
            readonly property bool held: root.held === me.name && here
            readonly property var spot: root.land && !held ? root.land[index] ?? me : me
            readonly property var twins: root.all.filter(s => s.on && s.mirror === me.name).map(s => s.name)
            objectName: "screen " + me.name
            x: root.px(spot.x) + 3 + (drag.active ? drag.activeTranslation.x : 0)
            y: root.py(spot.y) + 3 + (drag.active ? drag.activeTranslation.y : 0)
            z: held ? 3 : on ? 2 : 1
            width: Math.max(1, me.w * root.scale_ - 6); height: Math.max(1, me.h * root.scale_ - 6)
            property bool ready: false
            Component.onCompleted: Qt.callLater(() => ready = true)
            Behavior on x { enabled: tile.ready && !drag.active; Go {} }
            Behavior on y { enabled: tile.ready && !drag.active; Go {} }
            Behavior on width { enabled: tile.ready; Go {} }
            Behavior on height { enabled: tile.ready; Go {} }
            opacity: here ? 1 : 0
            visible: opacity > 0
            enabled: here
            Behavior on opacity { Go {} }
            scale: held ? 1.03 : 1
            Behavior on scale { NumberAnimation { duration: Look.quick } }
            Accessible.name: me.name + ", " + me.words
            onClicked: { forceActiveFocus(Qt.MouseFocusReason); Rt.call("displays.pick", me.name) }
            Keys.onPressed: event => {
                const way = ({ [Qt.Key_Left]: [-1, 0], [Qt.Key_Right]: [1, 0], [Qt.Key_Up]: [0, -1], [Qt.Key_Down]: [0, 1] })[event.key];
                if (!way || root.fixed) return;
                event.accepted = true;
                root.win.ask("displays.aside", [me.name, ...way]);
            }
            DragHandler {
                id: drag
                target: null
                enabled: !root.fixed && tile.here
                cursorShape: active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                onActiveChanged: {
                    if (active) { root.hand = Qt.point(0, 0); root.held = tile.me.name; Rt.call("displays.pick", tile.me.name); return }
                    if (root.held === tile.me.name) root.drop(tile.index);
                }
                onActiveTranslationChanged: if (active) { root.hand = Qt.point(activeTranslation.x, activeTranslation.y); root.look(tile.index) }
            }
            Rectangle {
                id: back
                anchors.fill: parent
                radius: Look.round(9)
                color: Look.mix(Look.ink, Look.second, 0.12)
                /// The corners of the picture stay within the round ones.
                readonly property real inset: Math.max(1, radius * 0.3)
                Thumb { // what hangs on it
                    anchors { fill: parent; margins: back.inset }
                    visible: !!tile.me.wall
                    file: tile.me.wall ?? ""
                    opacity: tile.on || tile.hot ? 0.85 : 0.65
                    Behavior on opacity { NumberAnimation { duration: Look.quick } }
                }
                Rectangle { // so that the words can be read on any picture
                    anchors { fill: parent; margins: back.inset }
                    gradient: Gradient { GradientStop { position: 0; color: Look.fade(Look.ink, 0.2) } GradientStop { position: 0.5; color: Look.fade(Look.ink, 0.74) } GradientStop { position: 1; color: Look.fade(Look.ink, 0.2) } }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: Look.fade(Look.accent, tile.on ? 0.1 : 0)
                    border { width: tile.on ? 2 : 1; color: tile.on || tile.hot ? Look.accent : Look.fade(Look.line, 0.9) }
                    Behavior on color { ColorAnimation { duration: Look.quick } }
                    Behavior on border.color { ColorAnimation { duration: Look.quick } }
                }
            }
            Column {
                anchors.centerIn: parent
                width: parent.width - 12
                spacing: 4
                Words { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: tile.me.name; font.pixelSize: 14; color: tile.on ? Look.accent : Look.fg }
                Words { mono: true; visible: tile.height > 62; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: tile.width > 150 ? tile.me.words + "  " + tile.me.rate : tile.me.words; font.pixelSize: 10; color: Look.dim }
                Words { visible: tile.twins.length > 0 && tile.height > 80; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: "also on " + tile.twins.join(", "); font.pixelSize: 10; color: Look.second }
            }
        }
    }
}
