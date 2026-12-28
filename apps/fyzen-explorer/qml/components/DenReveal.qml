import QtQuick

// Keep the file views laid out at full size throughout the shell reveal.
// Retire the clipping region and temporary frame at rest.
Item {
    id: root
    default property alias content: body.data
    // Start fully drawn when the compositor owns the window transition.
    // An explicit preview can still play the effect inside the window.
    property bool compositorManaged: false
    property real timeline: compositorManaged ? 1 : 0
    readonly property bool animateWindow: !compositorManaged && duration > 0
    // Quantize only the frame drawing. The animation clock still reaches
    // either endpoint on schedule, including when Den changes the FPS cap.
    readonly property int steps: Math.max(1, Math.round(animation.duration * Tema.frame.fps / 1000))
    readonly property real progress: timeline === 0 || timeline === 1 || Tema.frame.fps >= 60
        ? timeline : Math.floor(timeline * steps) / steps
    readonly property string style: Tema.reveal
    readonly property bool centered: style !== "scan" && style !== "sweep"
    readonly property bool vertical: style === "scan"
    function ramp(start, end) {
        const v = Math.max(0, Math.min(1, (progress - start) / (end - start)))
        return v * v * (3 - 2 * v)
    }
    readonly property real travel: style === "fade" ? 1 : centered
        ? 1 - Math.pow(1 - ramp(0.42, 1), 2.2) : ramp(0.15, 1)
    readonly property real fade: style === "fade" ? ramp(0, 1) : centered ? ramp(0.46, 0.78) : ramp(0.16, 0.45)
    property bool closing: false
    signal dismissed()
    property int duration: !Tema.desktop || Tema.reduzir ? 0 : Tema.subtle ? Tema.rapido : Tema.frame.duration
    function play() {
        if (closing) return
        animation.stop()
        timeline = duration > 0 ? 0 : 1
        if (duration > 0) animation.start()
    }
    function dismiss() {
        if (closing) return
        animation.stop()
        closing = true
        animation.start()
    }
    Component.onCompleted: if (!compositorManaged) Qt.callLater(play)
    NumberAnimation {
        id: animation
        target: root; property: "timeline"
        to: root.closing ? 0 : 1
        duration: root.closing ? Math.min(300, root.duration * 0.5) : root.duration
        onFinished: if (root.closing) root.dismissed()
    }
    onDurationChanged: if (!duration && animation.running) animation.complete()
    DenFrame {
        visible: root.progress < 1 && Tema.hologram && Tema.efeitos && root.style !== "fade"
        progress: root.progress
        travel: root.travel
        vertical: root.vertical
        centered: root.centered
        focusLight: 1
    }
    Item {
        id: shutter
        opacity: root.fade
        clip: root.travel < 1
        width: root.width * (root.vertical ? 1 : root.travel)
        height: root.height * (root.vertical ? root.travel : 1)
        x: root.centered ? (root.width - width) / 2 : 0
        y: root.centered ? (root.height - height) / 2 : 0
        Item {
            id: body
            x: -shutter.x; y: -shutter.y
            width: root.width; height: root.height
        }
    }
}
