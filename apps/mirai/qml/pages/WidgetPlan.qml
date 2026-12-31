import QtQuick
import Rt
import ".."

// Where the widgets lie, small: on every screen, or in the Game Bar. Drag one, or
// go to it with Tab and move it with the arrow keys. How large each is only the
// shell knows exactly.
Item {
    id: root
    property var win
    property var o
    property string picked: ""
    signal pick(string key)
    signal unfold(string key)           // its settings are wanted
    /// The Game Bar is as large as the main screen. It takes its turn when the other plan is gone.
    property bool game: o.game
    readonly property bool wanted: o.game
    onWantedChanged: if (Look.motion) turn.restart(); else game = wanted
    SequentialAnimation {
        id: turn
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: Look.quick }
        ScriptAction { script: root.game = root.wanted }
        NumberAnimation { target: root; property: "opacity"; to: 1; duration: Look.slow }
    }
    readonly property var screens: game ? o.screens.filter(s => s.main).map(s => Object.assign({}, s, { x: 0, y: 0 })) : o.screens
    readonly property var box: {
        const s = screens.length ? screens : [{ x: 0, y: 0, w: 1920, h: 1080 }];
        const x = Math.min(...s.map(m => m.x)), y = Math.min(...s.map(m => m.y));
        return { x: x, y: y, w: Math.max(...s.map(m => m.x + m.w)) - x, h: Math.max(...s.map(m => m.y + m.h)) - y };
    }
    readonly property real scale_: Math.min(width / box.w, 300 / box.h)
    implicitHeight: box.h * scale_
    Behavior on implicitHeight { NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } }

    function place(key, x, y) { win.latest("place " + key, () => win.ask("widgets.place", [key, x, y])) }

    Repeater {
        model: root.screens.length
        Item {
            id: screen
            required property int index
            readonly property var me: root.screens[index] ?? { name: "", x: 0, y: 0, w: 1, h: 1, main: false, wall: "" }
            readonly property real k: root.scale_
            // Where what is dragged keeps in line: with the middle, the quarters and the others.
            property var line: null
            x: (root.width - root.box.w * k) / 2 + (me.x - root.box.x) * k + 3
            y: (me.y - root.box.y) * k
            width: me.w * k - 6; height: me.h * k - 6
            Rectangle {
                anchors.fill: parent
                radius: Look.round(8)
                gradient: Gradient { GradientStop { position: 0; color: Look.fade(Look.ink, 0.85) } GradientStop { position: 1; color: Look.fade(Look.mix(Look.bg, Look.second, 0.12), 0.85) } }
                border { width: 1; color: Look.fade(Look.line, 0.8) }
            }
            Thumb { visible: !!screen.me.wall && !root.game; anchors { fill: parent; margins: 1 } file: screen.me.wall ?? ""; glyph: ""; opacity: 0.45 }
            Words { anchors { left: parent.left; bottom: parent.bottom; margins: 7 } mono: true; text: root.game ? "Game Bar" : screen.me.name; color: Look.fade(Look.dim, 0.9); font.pixelSize: 10; visible: root.game || root.screens.length > 1 }
            Rectangle { visible: opacity > 0; opacity: screen.line?.x !== undefined ? 1 : 0; x: (screen.line?.x ?? 0) * parent.width; width: 1; height: parent.height; color: Look.fade(Look.accent, 0.7); Behavior on opacity { NumberAnimation { duration: Look.quick } } }
            Rectangle { visible: opacity > 0; opacity: screen.line?.y !== undefined ? 1 : 0; y: (screen.line?.y ?? 0) * parent.height; width: parent.width; height: 1; color: Look.fade(Look.accent, 0.7); Behavior on opacity { NumberAnimation { duration: Look.quick } } }
            Repeater {
                id: marks
                model: Rt.lists.spots
                Item {
                    id: mark
                    required property int index
                    required property string key
                    required property string title
                    required property string symbol
                    required property bool game
                    required property string screen
                    required property real px
                    required property real py
                    required property real wide
                    required property real high
                    required property real turn
                    required property string tone
                    required property string back
                    required property bool locked
                    required property bool away
                    required property real clear
                    readonly property bool here: game === root.game && (game || !screen || screen === parent.me.name)
                    readonly property bool on: root.picked === key
                    readonly property color hue: tone.startsWith("#") ? tone : Look.tone(tone)
                    readonly property var plan: parent
                    // While it is held it shows its own place; what comes back is a little later.
                    property bool held: false
                    property real ownX: px
                    property real ownY: py
                    onPxChanged: free()
                    onPyChanged: free()
                    function free() { if (!drag.active && Math.abs(px - ownX) < 1e-4 && Math.abs(py - ownY) < 1e-4) held = false }
                    Timer { id: settle; interval: 900; onTriggered: if (!drag.active) mark.held = false }
                    readonly property real atX: held ? ownX : px
                    readonly property real atY: held ? ownY : py
                    function put(x, y) {
                        ownX = Math.round(Math.max(0, Math.min(1, x)) * 1e4) / 1e4; ownY = Math.round(Math.max(0, Math.min(1, y)) * 1e4) / 1e4;
                        held = true; settle.restart();
                        root.place(key, ownX, ownY);
                    }
                    visible: here
                    enabled: here
                    x: atX * plan.width - width / 2; y: atY * plan.height - height / 2
                    width: Math.max(18, Math.min(plan.width, wide * plan.k)); height: Math.max(16, Math.min(plan.height, high * plan.k))
                    // What the pointer or the keys are at is on top.
                    z: drag.active ? 3 : on ? 2 : over.hovered ? 1 : 0
                    rotation: turn
                    opacity: away ? 0.4 : 1
                    component Move: NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic }
                    Behavior on x { enabled: !mark.held; Move {} }
                    Behavior on y { enabled: !mark.held; Move {} }
                    Behavior on width { Move {} }
                    Behavior on height { Move {} }
                    Behavior on rotation { Move {} }
                    Behavior on opacity { Move {} }
                    objectName: "spot " + key
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: `${title}, ${Math.round(atX * 100)} % across, ${Math.round(atY * 100)} % down${locked ? ", locked" : ""}`
                    onActiveFocusChanged: if (activeFocus) root.pick(key)
                    Keys.onPressed: event => {
                        const far = event.modifiers & Qt.ShiftModifier ? 10 : 1, w = plan.me.w, h = plan.me.h;
                        const way = ({ [Qt.Key_Left]: [-1, 0], [Qt.Key_Right]: [1, 0], [Qt.Key_Up]: [0, -1], [Qt.Key_Down]: [0, 1] })[event.key];
                        if (way && !locked) put(atX + way[0] * far / w, atY + way[1] * far / h);
                        else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) root.unfold(key);
                        else if (!way) return;
                        event.accepted = true;
                    }
                    Rectangle {
                        anchors.fill: parent
                        antialiasing: mark.rotation !== 0
                        radius: Look.round(Math.min(8, height / 3))
                        color: Look.fade(Look.mix(Look.bg, mark.hue, mark.on || drag.active ? 0.3 : 0.14), mark.back === "none" ? 0.55 : mark.back === "glass" ? 0.8 : 0.97)
                        border { width: 1; color: Look.fade(mark.hue, mark.activeFocus || drag.active ? 1 : mark.on ? 0.9 : over.hovered ? 0.75 : mark.back === "none" ? 0.3 : 0.5) }
                        Behavior on color { ColorAnimation { duration: Look.quick } }
                        Behavior on border.color { ColorAnimation { duration: Look.quick } }
                    }
                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        opacity: Math.max(0.4, mark.clear)
                        Text { id: sign; anchors.verticalCenter: parent.verticalCenter; text: mark.symbol; color: mark.hue; font { family: Look.symbols; pixelSize: Math.max(11, Math.min(18, mark.height * 0.6)) } }
                        Words { visible: mark.width > implicitWidth + sign.width + 14 && mark.height > 15; anchors.verticalCenter: parent.verticalCenter; text: mark.title; font.pixelSize: 10; color: Look.fg }
                    }
                    Glyph { visible: mark.locked; anchors { right: parent.right; top: parent.top; margins: 2 } text: "\u{F033E}"; size: 8; color: mark.hue }
                    HoverHandler { id: over; cursorShape: mark.locked ? Qt.PointingHandCursor : drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor }
                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: mark.forceActiveFocus(Qt.MouseFocusReason); onDoubleTapped: root.unfold(mark.key) }
                    DragHandler {
                        id: drag
                        target: null
                        enabled: !mark.locked
                        property real fromX
                        property real fromY
                        onActiveChanged: {
                            if (active) { fromX = mark.atX; fromY = mark.atY; mark.forceActiveFocus(Qt.MouseFocusReason) }
                            else { screen.line = null; settle.restart() }
                        }
                        // Its hand is where the pointer is, however the widget is turned.
                        onCentroidChanged: {
                            if (!active) return;
                            const from = mark.plan.mapFromItem(null, centroid.scenePressPosition), to = mark.plan.mapFromItem(null, centroid.scenePosition);
                            const x = near(fromX + (to.x - from.x) / mark.plan.width, "px", mark.plan.width), y = near(fromY + (to.y - from.y) / mark.plan.height, "py", mark.plan.height);
                            screen.line = Object.assign({}, x[1] ? { x: x[0] } : {}, y[1] ? { y: y[0] } : {});
                            mark.put(x[0], y[0]);
                        }
                        function near(v, what, long) {
                            const lines = [0.25, 0.5, 0.75];
                            for (let i = 0; i < marks.count; i++) { const m = marks.itemAt(i); if (m && m !== mark && m.here) lines.push(m[what]) }
                            const best = lines.sort((a, b) => Math.abs(a - v) - Math.abs(b - v))[0];
                            return Math.abs(best - v) * long < 4 ? [best, true] : [v, false];
                        }
                    }
                }
            }
        }
    }
}
