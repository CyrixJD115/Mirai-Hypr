import QtQuick

// A little desktop where a window comes, a workspace slides, and the window
// leaves again. How far each of them is at which moment was worked out before.
Item {
    id: root
    property var film: ({ opens: ["", 1], shuts: ["", 1], slide: "", shown: [0, 1], space: [0, 0] })
    property real whole: 3.2
    property real turn: 2.2
    property real time: 0
    clip: true
    readonly property real t: time - Math.floor(time / whole) * whole
    readonly property var how: t > turn ? film.shuts : film.opens
    readonly property real shown: read(film.shown)
    readonly property real space: read(film.space)
    function read(reel) {
        const x = t / whole * (reel.length - 1), i = Math.min(reel.length - 2, Math.floor(x));
        return reel[i] + (reel[i + 1] - reel[i]) * (x - i);
    }
    // Two workspaces; the second follows the first.
    readonly property bool fades: film.slide.startsWith("fade")
    readonly property bool both: film.slide.startsWith("slidefade")
    readonly property real far: fades ? 0 : both ? 0.2 : 1
    readonly property real alongX: film.slide.startsWith("slidevert") ? 0 : width * far
    readonly property real alongY: film.slide.startsWith("slidevert") ? height * far : 0
    readonly property real gone: fades || both ? 1 - space : 1
    readonly property real come: fades || both ? space : 1

    component One: Pane { dx: -root.alongX * root.space; dy: -root.alongY * root.space; a: root.space < 0.999 ? root.gone : 0 }
    One { px: 0.08; py: 0.14; pw: 0.38; ph: 0.72; tone: Look.line }
    One { px: 0.5; py: 0.14; pw: 0.42; ph: 0.72; s: root.shown; how: root.how }
    Pane { px: 0.18; py: 0.16; pw: 0.64; ph: 0.68; dx: root.alongX * (1 - root.space); dy: root.alongY * (1 - root.space); a: root.space > 0.001 ? root.come : 0; s: root.space < 0.999 ? 1 : root.shown; how: root.how }
}
