import QtQuick

// Behind everything: light, dots, and the theme's emblem in its orbit. There is
// one emblem in the window, and it goes where a page wants it.
Item {
    id: root
    property Pulse pulse
    property point pointer: Qt.point(0, 0)
    property bool near: false
    /// How wide the darker part on the left is.
    property real side: 0
    property real charge: 0
    property real energy: 0
    /// Where the emblem is to be: its middle, the radius of its core, how strong.
    property vector4d goal: Qt.vector4d(0, 0, 17, 0.9)
    /// Goes along with what is scrolled, without delay unless it is `loose`.
    property real shift: 0
    property bool loose: false
    Behavior on shift { enabled: root.loose && Look.motion; Calm { epsilon: 0.2 } }

    /// It comes in from the edge when the window opens.
    property bool inside: false
    property bool settled: false
    property real cx: inside ? goal.x : width
    property real cy: inside ? goal.y : height * 0.5
    property real core: inside ? goal.z : 40
    property real strength: inside ? goal.w : 0
    Behavior on cx { enabled: root.settled && Look.motion; Calm { epsilon: 0.2 } }
    Behavior on cy { enabled: root.settled && Look.motion; Calm { epsilon: 0.2 } }
    Behavior on core { enabled: root.settled && Look.motion; Calm { epsilon: 0.05 } }
    Behavior on strength { enabled: root.settled && Look.motion; Calm {} }
    function enter() { settled = true; inside = true }

    // Light that trails behind the pointer.
    property real px: pointer.x
    property real py: pointer.y
    onPointerChanged: if (!Look.motion || !near) { px = pointer.x; py = pointer.y } else trail.running = true
    FrameAnimation {
        id: trail
        running: false
        onTriggered: {
            const k = 1 - Math.exp(-Math.min(frameTime, 0.1) * 9), x = root.pointer.x - root.px, y = root.pointer.y - root.py;
            if (Math.abs(x) + Math.abs(y) < 0.4) { root.px = root.pointer.x; root.py = root.pointer.y; running = false }
            else { root.px += x * k; root.py += y * k }
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: !Look.effects
        gradient: Gradient { GradientStop { position: 0; color: Look.ink } GradientStop { position: 1; color: Look.bg } }
    }
    Image {
        id: art
        source: Look.o.logo ? "file://" + Look.o.logo : "qrc:/art/mirai.svg"
        sourceSize: Qt.size(384, 384)
        fillMode: Image.PreserveAspectFit
        mipmap: true
        visible: false
        onStatusChanged: if (status === Image.Error) source = "qrc:/art/mirai.svg"
    }
    Loader {
        anchors.fill: parent
        active: Look.effects && root.width > 0
        sourceComponent: ShaderEffect {
            property real time: root.pulse.scene
            property real near: root.near ? 1 : 0
            Behavior on near { NumberAnimation { duration: Look.slow } }
            property real fine: Screen.devicePixelRatio
            property vector2d size: Qt.vector2d(width, height)
            property vector2d pointer: Qt.vector2d(root.px, root.py)
            property vector4d orbit: Qt.vector4d(root.cx, root.cy + root.shift, root.core, Math.max(0, Math.min(1, root.strength)))
            property vector4d light: Qt.vector4d(Math.max(0.2, Look.o.ownLine ?? 1), Look.o.ownGlow ?? 1, Math.min(1, Look.grid), Look.heavy ? 1.35 : 1)
            property real amount: Math.min(1, Look.icon)
            property real dots: Math.min(1, Look.dots)
            readonly property real most: Math.max(1, art.implicitWidth, art.implicitHeight)
            property vector2d face: Qt.vector2d(Math.max(1, art.implicitWidth) / most, Math.max(1, art.implicitHeight) / most)
            property real side: root.side
            property real across: most * fine
            property real charge: root.charge
            property real energy: root.energy
            property var emblem: art
            property color ink: Look.ink
            property color bg: Look.bg
            property color accent: Look.accent
            property color second: Look.second
            property color line: Look.line
            blending: false
            fragmentShader: "qrc:/art/backdrop.frag.qsb"
        }
    }
    Loader { // without a graphics card
        active: !Look.effects
        sourceComponent: Emblem { x: root.cx - width / 2; y: root.cy + root.shift - height / 2; width: root.core * 2; height: width; opacity: root.strength }
    }
}
