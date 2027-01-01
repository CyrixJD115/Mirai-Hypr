import QtQuick
import Rt
import "../den"

// One screen, frozen. The desk goes on beyond its edges, so places are the desk's.
FocusScope {
    id: root
    property var win
    property Chooser chooser
    property Studio studio
    property var screen             // { name, x, y, w, h, scale, file }
    readonly property var hole: chooser.hole
    readonly property bool mine: chooser.screen?.name === screen.name
    function x_(v) { return v - screen.x }
    function y_(v) { return v - screen.y }
    focus: true
    /// The keys are for choosing again, not for a number that was typed.
    function hold() { touch.forceActiveFocus() }
    Accessible.role: Accessible.Pane
    Accessible.name: "Screen " + screen.name + (mine && chooser.now ? ". Lit: " + chooser.name(chooser.now) : "")
    readonly property alias hand: touch
    readonly property alias dark: night
    readonly property alias picture: art
    readonly property bool ready: art.status === Image.Ready

    Image {
        id: art
        width: root.screen.w; height: root.screen.h
        source: root.screen.file ? "file://" + root.screen.file : ""
        asynchronous: true
        smooth: false
    }
    Image {
        readonly property var p: root.chooser.still.pointer
        visible: opacity > 0
        opacity: p && root.chooser.pointer ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Look.quick } }
        x: root.x_(p?.x ?? 0); y: root.y_(p?.y ?? 0); width: p?.w ?? 0; height: p?.h ?? 0
        source: p?.file ? "file://" + p.file : ""
        smooth: false
    }

    Item {
        id: all
        visible: root.ready
        anchors.fill: parent
        clip: true
        opacity: root.chooser.leaving ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Look.quick } }

        // The marks, where the region lets them be seen.
        Item {
            id: cut
            x: root.x_(root.hole?.x ?? 0); y: root.y_(root.hole?.y ?? 0); width: root.hole?.w ?? 0; height: root.hole?.h ?? 0
            clip: true
            Loader {
                id: board
                active: root.win.drawn; asynchronous: true
                x: -cut.x; y: -cut.y; width: root.width; height: root.height
                sourceComponent: Board {
                    studio: root.studio
                    zoom: 1 / root.chooser.fine
                    at: Qt.point(root.chooser.still.all.x - root.screen.x, root.chooser.still.all.y - root.screen.y)
                    wide: root.chooser.still.all.w * root.chooser.fine; tall: root.chooser.still.all.h * root.chooser.fine
                    still: root.studio.tool === ""
                }
            }
        }

        // ---- darker where it is not ----
        Item {
            id: night
            property real strength: root.chooser.near || root.chooser.region ? root.chooser.region ? 0.58 : 0.42 : 0
            Behavior on strength { NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } }
            anchors.fill: parent
            // From one thing to the next it glides. What is dragged is there at once.
            property real l: root.x_(root.hole?.x ?? 0)
            property real t: root.y_(root.hole?.y ?? 0)
            property real r: root.x_((root.hole?.x ?? 0) + (root.hole?.w ?? 0))
            property real b: root.y_((root.hole?.y ?? 0) + (root.hole?.h ?? 0))
            readonly property bool glide: Look.motion && !root.chooser.grip && begun
            property bool begun: false
            component Glide: Behavior { enabled: night.glide; NumberAnimation { duration: Look.quick * 1.2; easing.type: Easing.OutCubic } }
            Glide on l {}
            Glide on t {}
            Glide on r {}
            Glide on b {}
            Timer { running: root.hole !== null && !night.begun; interval: 60; onTriggered: night.begun = true }
            component Dark: Rectangle { color: Look.ink; opacity: night.strength }
            readonly property real cl: Math.max(0, Math.min(width, l))
            readonly property real cr: Math.max(cl, Math.min(width, r))
            readonly property real ct: Math.max(0, Math.min(height, t))
            readonly property real cb: Math.max(ct, Math.min(height, b))
            Dark { width: parent.width; height: night.ct }
            Dark { y: night.cb; width: parent.width; height: parent.height - night.cb }
            Dark { y: night.ct; width: night.cl; height: night.cb - night.ct }
            Dark { x: night.cr; y: night.ct; width: parent.width - night.cr; height: night.cb - night.ct }
            Reticle { visible: root.hole !== null; x: night.l; y: night.t; width: night.r - night.l; height: night.b - night.t; strong: root.chooser.region ? 1 : 0.8 }
        }

        // ---- the hand ----
        MouseArea {
            id: touch
            objectName: "shade " + root.screen.name
            anchors.fill: parent
            // With a tool, inside of the region the board has it.
            readonly property bool drawing: root.studio.tool !== "" && root.chooser.region !== null
            function mine(m) { return drawing && root.chooser.has(root.chooser.region, m.x + root.screen.x, m.y + root.screen.y) }
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            readonly property bool inside: root.chooser.region !== null && root.chooser.has(root.chooser.region, mouseX + root.screen.x, mouseY + root.screen.y)
            cursorShape: drawing && inside ? Qt.CrossCursor : inside ? root.chooser.grip === "move" ? Qt.ClosedHandCursor : Qt.OpenHandCursor : Qt.CrossCursor
            onPressed: m => {
                root.hold();
                if (m.button === Qt.RightButton) { if (root.chooser.region) root.chooser.set(null); else root.chooser.hold(root.chooser.lit); return }
                if (mine(m)) { m.accepted = false; return }
                root.chooser.press(m.x + root.screen.x, m.y + root.screen.y, inside ? "move" : "new", m.modifiers);
            }
            onPositionChanged: m => {
                root.chooser.over(m.x + root.screen.x, m.y + root.screen.y);
                if (pressedButtons & Qt.LeftButton) root.chooser.drag(m.x + root.screen.x, m.y + root.screen.y, m.modifiers);
            }
            onReleased: m => { if (m.button === Qt.LeftButton) root.chooser.release(m.x + root.screen.x, m.y + root.screen.y) }
            onDoubleClicked: m => { if (inside) root.chooser.take("") }
            onWheel: w => { if (!root.chooser.region) root.chooser.deeper(w.angleDelta.y > 0 ? -1 : 1) }
        }
        // The rest comes a moment later: what counts is how soon the screen stands still.
        Loader { anchors.fill: parent; active: root.win.drawn; asynchronous: true; sourceComponent: Over { shade: root } }
    }
    Keys.onPressed: event => event.accepted = root.chooser.key(event)
    Keys.onTabPressed: event => event.accepted = root.chooser.key(event)
    Keys.onBacktabPressed: event => event.accepted = root.chooser.key(event)
}
