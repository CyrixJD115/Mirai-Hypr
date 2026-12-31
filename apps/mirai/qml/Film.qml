import QtQuick

// A small painted window that opens and closes with the very shader that the
// Hyprland plugin runs; src/pages/animations.rs says how it is moved. Only
// `time` makes it play, so whoever has the clock stops it.
Item {
    id: root
    property var f: ({})            // Rt.state.films
    property int opens: 7
    property int closes: 7
    property real time: 0
    property bool large: false
    property bool seen: true

    readonly property int round: Math.floor(time / f.whole)
    readonly property real t: time - round * f.whole
    readonly property bool closing: t >= f.shut
    readonly property int turn: round * 2 + (closing ? 1 : 0)
    readonly property int style: { const s = closing ? closes : opens; return s === f.surprise ? f.turns[turn % f.turns.length] : s }
    readonly property real gone: {
        const reel = f.reels[f.kinds[style]], x = t / f.whole * (reel.length - 1), i = Math.min(reel.length - 2, Math.floor(x));
        return reel[i] + (reel[i + 1] - reel[i]) * (x - i);
    }
    readonly property color accent: f.accent ? f.accent : Look.accent

    Loader {
        anchors.fill: parent
        active: Look.effects && root.seen
        sourceComponent: ShaderEffect {
            readonly property real zoom: root.f.zoom[root.large ? 1 : 0]
            visible: root.gone < 1
            property real p: root.gone
            property real twist: root.f.twist
            property real seed: root.turn * 0.379 % 1
            property real glow: root.f.glow
            property real effect: root.style
            property real detail: root.f.detail ? 1 : 0
            property real several: 2
            property vector2d size: Qt.vector2d(width * zoom, height * zoom)
            property vector2d pixel: Qt.vector2d(zoom / Screen.devicePixelRatio, zoom / Screen.devicePixelRatio)
            // Room around it, for sparks and light.
            property vector4d box: Qt.vector4d(size.x * root.f.room, size.y * root.f.room, size.x * (1 - 2 * root.f.room), size.y * (1 - 2 * root.f.room))
            property color tone: root.accent
            property color inside: Look.mix(Look.bg, Look.line, 0.35)
            property color words: Look.dim
            fragmentShader: "qrc:/films/effect.frag.qsb"
        }
    }
    Loader { // without a graphics card there is only the window
        anchors.centerIn: parent
        width: parent.width * 0.82; height: parent.height * 0.82
        active: !Look.effects && root.seen
        sourceComponent: Pane { pw: 1; ph: 1; s: 1 - root.gone; how: ["popin", 0.87]; tone: root.accent }
    }
}
