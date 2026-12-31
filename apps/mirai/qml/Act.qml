import QtQuick

// One of Hyprland's animations by itself, as fast as it is. `v` is how far it
// has come, from 0 to 1, and may overshoot.
Item {
    id: root
    property string leaf: "windowsIn"
    property string style: ""
    property var how: ["fade", 1]
    property real v: 1
    /// What is played now: another one comes once this one is gone.
    property string shown: ""
    clip: true
    Component.onCompleted: shown = leaf
    onLeafChanged: if (shown && shown !== leaf) other.restart()
    SequentialAnimation {
        id: other
        NumberAnimation { target: stage; property: "opacity"; to: 0; duration: Look.quick }
        ScriptAction { script: root.shown = root.leaf }
        NumberAnimation { target: stage; property: "opacity"; to: 1; duration: Look.quick }
    }
    Item {
        id: stage
        anchors { fill: parent; margins: 1 }
        readonly property bool up: root.style.startsWith("slidevert")
        readonly property bool soft: root.style.startsWith("fade") || root.style.startsWith("slidefade")
        readonly property real far: root.style.startsWith("fade") ? 0 : root.style.startsWith("slidefade") ? 0.2 : 1
        readonly property real v: root.v
        Loader {
            anchors.fill: parent
            sourceComponent: ({ windowsIn: window, windowsOut: window, windowsMove: move, workspaces: space, specialWorkspace: pad, layers: layer, fade: fade, border: edge, zoomFactor: zoom })[root.shown] ?? null
        }
    }
    component Left: Pane { px: 0.06; py: 0.12; pw: 0.4; ph: 0.76; tone: Look.line }
    component Right: Pane { px: 0.5; py: 0.12; pw: 0.44; ph: 0.76 }
    Component { id: window; Item { Left {} Right { s: root.shown === "windowsOut" ? 1 - root.v : root.v; how: root.how } } }
    Component { id: move; Item { Pane { px: 0.06 + 0.36 * root.v; py: 0.12 + 0.1 * root.v; pw: Math.max(0, 0.32 + 0.2 * root.v); ph: Math.max(0, 0.5 + 0.16 * root.v) } } }
    Component {
        id: space
        Item {
            component Off: Pane { property real at: 0; dx: stage.up ? 0 : at * stage.width * stage.far; dy: stage.up ? at * stage.height * stage.far : 0; a: stage.soft ? 1 - Math.abs(at) : 1 }
            Off { at: -root.v; px: 0.06; py: 0.12; pw: 0.4; ph: 0.76; tone: Look.line }
            Off { at: -root.v; px: 0.5; py: 0.12; pw: 0.44; ph: 0.76 }
            Off { at: 1 - root.v; px: 0.14; py: 0.12; pw: 0.72; ph: 0.76 }
        }
    }
    Component {
        id: pad
        Item {
            Left { a: 1 - 0.5 * root.v } Right { tone: Look.line; a: 1 - 0.5 * root.v }
            Pane { px: 0.2; py: 0.2; pw: 0.6; ph: 0.6; dx: stage.up ? 0 : (1 - root.v) * stage.width * stage.far; dy: stage.up ? (root.v - 1) * stage.height * stage.far : 0; a: stage.soft ? root.v : 1; tone: Look.second }
        }
    }
    Component {
        id: layer
        Item {
            Left {} Right { tone: Look.line }
            Pane { px: 0.62; py: 0.06; pw: 0.34; ph: 0.88; s: root.how[0] === "slide" ? 1 : root.v; how: root.how[0] === "slide" ? ["fade", 1] : root.how; dx: root.how[0] === "slide" ? (1 - root.v) * stage.width * 0.4 : 0; tone: Look.second }
        }
    }
    Component { id: fade; Item { Left {} Right { a: root.v } } }
    Component { id: edge; Item { Left { tone: Look.mix(Look.accent, Look.line, Math.max(0, Math.min(1, root.v))) } Right { tone: Look.mix(Look.line, Look.accent, Math.max(0, Math.min(1, root.v))) } } }
    Component { id: zoom; Item { scale: 1 + 0.7 * root.v; Left {} Right {} } }
}
