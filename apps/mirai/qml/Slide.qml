import QtQuick

// A sliding control. While it is moved it shows its own value: what comes back
// from the settings is a little later.
Item {
    id: root
    property real from: 0
    property real to: 1
    property real step: 0.01
    property real value: 0
    property real zero: from        // where the light begins; one that goes both ways has it in the middle
    property real own: 0
    property bool held: false
    property color tone: Look.accent
    /// Places where a drag comes to rest when it is near. Page Up and Page Down go from one to the next.
    property var stops: []
    readonly property real shown: held ? own : value
    readonly property bool hot: over.hovered || area.pressed || activeFocus
    signal moved(real value)
    implicitWidth: 210; implicitHeight: 20
    activeFocusOnTab: true
    Accessible.role: Accessible.Slider

    function put(v) {
        const snapped = Math.max(from, Math.min(to, from + Math.round((v - from) / step) * step));
        const clean = Number(snapped.toFixed(6));
        if (clean === shown) return;
        own = clean; held = true;
        settle.restart();
        moved(clean);
    }
    onValueChanged: if (!area.pressed && value === own) held = false
    // Refused, or changed by someone else meanwhile.
    Timer { id: settle; interval: 900; onTriggered: if (area.pressed) restart(); else root.held = false }
    Keys.onLeftPressed: put(shown - step)
    Keys.onRightPressed: put(shown + step)
    Keys.onPressed: event => {
        const next = event.key === Qt.Key_Home ? from : event.key === Qt.Key_End ? to
            : event.key === Qt.Key_PageUp ? stops.find(s => s > shown) : event.key === Qt.Key_PageDown ? stops.filter(s => s < shown).pop() : undefined;
        if (next === undefined || !stops.length) return;
        put(next);
        event.accepted = true;
    }
    HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }

    readonly property real room: width - 16
    function place(v) { return 8 + room * (to > from ? Math.max(0, Math.min(1, (v - from) / (to - from))) : 0) }
    readonly property real at: place(shown)
    readonly property real begin: zero > from ? place(zero) : 0
    Rectangle { x: 0; anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Look.fade(Look.line, 0.6) }
    Rectangle { x: Math.min(root.begin, root.at); anchors.verticalCenter: parent.verticalCenter; width: Math.abs(root.at - root.begin); height: 4; radius: 2; color: root.tone }
    Rectangle {
        readonly property real size: root.hot ? 16 : 13
        x: root.at - width / 2; anchors.verticalCenter: parent.verticalCenter
        width: size; height: size; radius: size / 2
        color: Look.fg
        border { width: root.hot ? 3 : 2; color: root.tone }
        Behavior on width { NumberAnimation { duration: Look.quick } }
        Behavior on height { NumberAnimation { duration: Look.quick } }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        preventStealing: true
        function go(x) {
            const v = root.from + (x - 8) / root.room * (root.to - root.from);
            root.put(root.stops.find(s => Math.abs(s - v) * root.room < 5 * (root.to - root.from)) ?? v);
        }
        onPressed: mouse => { root.forceActiveFocus(Qt.MouseFocusReason); go(mouse.x) }
        onPositionChanged: mouse => { if (pressed) go(mouse.x) }
    }
}
