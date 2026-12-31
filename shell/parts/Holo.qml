import QtQuick
import qs.core

// The frame everything lives in, at every place from modern to futuristic (see
// core/Style.qml). `shown` unfolds and folds it; what is inside turns up while it opens.
Item {
    id: root
    default property alias content: inside.content
    property bool shown: true
    property int duration: Motion.panelMs
    property bool unfold: false     // begin closed and open once it is there
    property bool flat: false       // the line lies down: for bars and long, low things
    property real cut: 14           // at the futuristic end
    property real radius: 24        // at the modern one
    property bool raised: body > 0  // false: it lies in another panel, and throws no shadow
    readonly property real corner: Style.ticks ? 0 : radius >= 24 ? Style.radius : Style.between(0, radius)
    readonly property string style: Style.reveal
    readonly property bool centered: style !== "scan" && style !== "sweep"
    readonly property bool revealVertical: centered ? flat : style === "scan"
    function ramp(start, end) {
        const v = Math.max(0, Math.min(1, (open - start) / (end - start)))
        return v * v * (3 - 2 * v)
    }
    // Both the shader and the contents use this one moving edge.
    readonly property real travel: style === "fade" ? 1 : centered
        ? 1 - Math.pow(1 - ramp(0.42, 1), 2.2) : ramp(0.15, 1)
    readonly property real near: style === "fade" ? ramp(0, 1) : centered ? ramp(0.46, 0.78) : ramp(0.16, 0.45)
    property real glow: 0.5
    property real body: 0.94
    property real grid: 1
    property real lit: 0
    property color tone: Theme.neon
    property color ink: Qt.tint(Theme.ink, Qt.alpha(tone, 0.035))
    property color soft: Theme.bg   // the raised surface of the modern end
    readonly property color surface: Style.mix(ink, soft, Style.shade)
    readonly property color steel: Qt.alpha(Theme.steel, 0.8)
    readonly property real solid: Math.min(1, body * Style.body / 0.94)
    // Without a GPU the shape is drawn plainly.
    readonly property bool drawn: GraphicsInfo.api !== GraphicsInfo.Software
    property real open: unfold ? 0 : 1
    readonly property bool gone: open <= 0.001
    signal closed()
    property string sound: ""       // "panel" or "menu": heard when it opens and closes
    readonly property real target: shown ? 1 : 0
    property bool ready: false
    // A newly mapped layer may briefly report zero or negative dimensions.
    readonly property bool sized: width > 0 && height > 0
    property bool waiting: false
    onSizedChanged: if (sized && waiting) move()
    onTargetChanged: if (ready) move()
    Component.onCompleted: {
        if (!shown) open = 0
        ready = true
        if (open !== target) move()
    }
    // Always settle a pending close, even if the tuner pauses mid-flight.
    readonly property bool animated: Settings.o.motion && duration > 0 && Motion.panelFps > 0
    onAnimatedChanged: if (ready && !animated && run.running) finish()
    function finish() {
        run.stop()
        open = target
        if (!shown) closed()
    }
    function move() {
        run.stop()
        waiting = shown && !sized
        if (waiting) return
        if (sound && (target || open > 0.5)) Sounds.play(sound + (target ? "-open" : "-close"))
        run.from = open
        run.durationMs = Math.round(Math.abs(target - open) * duration * (target ? 1 : 0.5))
        if (animated && run.durationMs > 0) run.start()
        else finish()
    }
    FrameClock {
        id: run
        property real from
        fps: Motion.panelFps
        onFrame: (seconds, elapsed) => {
            if (elapsed >= durationMs) root.finish()
            else root.open = from + (root.target - from) * elapsed / durationMs
        }
    }
    Behavior on lit { NumberAnimation { duration: Theme.slow } }
    ShaderEffect {
        readonly property real margin: 14
        anchors.fill: parent; anchors.margins: -margin
        visible: root.sized && !root.gone && root.drawn
        opacity: root.style === "fade" ? root.near : 1
        property real open: root.style === "fade" ? 1 : root.open
        property real travel: root.travel
        property real centered: root.centered ? 1 : 0
        property real flat_: root.revealVertical ? 1 : 0
        property real cut: root.cut * Style.cut / 14
        property real radius: root.corner
        property real shade: Style.shade
        property real shadow: root.raised && !Motion.plain ? Style.shadow : 0
        property real ticks: Style.ticks ? 1 : 0
        property real glow: root.glow * Style.glow * (Motion.plain ? 0.6 : 1)
        property real body: root.solid
        property real grid: Motion.plain ? 0 : root.grid * Style.grid
        property real lit: root.lit
        property vector2d size: Qt.vector2d(width, height)
        property real heavy: Style.heavy ? 1 : 0
        property real line: Style.line
        property color accent: root.tone
        property color inside: root.surface
        property color steel: root.steel
        fragmentShader: Qt.resolvedUrl("../shaders/holo.frag.qsb")
    }
    Rectangle {
        anchors.fill: parent
        visible: !root.gone && !root.drawn
        opacity: root.near
        radius: Math.min(root.corner, height / 2)
        border { width: 1; color: Style.mix(root.steel, root.tone, Math.min(1, Math.max(Style.line * 0.5, root.lit))) }
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(Qt.lighter(root.surface, 1 + 0.4 * Style.shade), root.solid) }
            GradientStop { position: 1; color: Qt.alpha(root.surface, root.solid) }
        }
    }
    Reveal {
        id: inside
        frame: root
        active: true
    }
}
