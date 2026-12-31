pragma Singleton
import QtQuick
import Rt

// The active theme's colours, and how much light and motion the desktop is to
// have. Nothing in this window has a colour of its own.
QtObject {
    id: root
    /// What is worn. The window puts it on, because a wave may have to take a picture first.
    property var o: Rt.state.look ?? ({})
    /// Where the last thing was pressed, in the window, and when. A new theme spreads from there.
    property point spark
    property real sparked: 0
    readonly property var c: o.colors ?? ({})

    readonly property bool motion: o.motion ?? false
    readonly property real speed: o.speed ?? 1
    /// How long a frame takes to open.
    readonly property int opening: motion ? Math.round(o.duration) : 0
    readonly property int quick: motion ? Math.round(140 / speed) : 0
    readonly property int slow: motion ? Math.round(300 / speed) : 0
    readonly property int wipe: motion ? 1100 : 0

    readonly property bool hologram: o.hologram ?? true
    readonly property string reveal: hologram ? o.reveal ?? "unfold" : "fade"
    /// Without a graphics card there are no shaders, only the plain shapes. The window knows.
    property bool effects: false

    property color accent: c.accent ?? "#808080"
    property color second: c.second ?? "#808080"
    property color danger: c.danger ?? "#808080"
    property color good: c.good ?? "#808080"
    property color bg: c.bg ?? "#101010"
    property color ink: c.ink ?? "#000000"
    property color fg: c.fg ?? "#ffffff"
    property color dim: c.dim ?? "#a0a0a0"
    property color line: c.line ?? "#505050"
    // The wave brings new colours. Without shaders they turn slowly instead.
    component Turn: Behavior { enabled: !root.effects && root.motion; ColorAnimation { duration: root.wipe * 0.8; easing.type: Easing.OutQuart } }
    Turn on accent {}
    Turn on second {}
    Turn on danger {}
    Turn on good {}
    Turn on bg {}
    Turn on ink {}
    Turn on fg {}
    Turn on dim {}
    Turn on line {}

    /// To read, and for what stands in columns, is typed or counts: numbers, codes, paths, keys.
    readonly property string font: "JetBrainsMono Nerd Font"
    readonly property string mono: "JetBrainsMono Nerd Font"
    /// The signs on buttons and beside names.
    readonly property string glyphs: "JetBrainsMono Nerd Font"
    readonly property string symbols: "Material Symbols Rounded"

    function fade(color, a) { return Qt.alpha(color, color.a * Math.max(0, Math.min(1, a))) }
    function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t) }
    /// How round something is: hardly, as a hologram.
    function round(r) { return hologram ? Math.min(r, 2.5) : r }
    /// The name of a tone in the panels' catalog.
    function tone(name) { return ({ second: second, text: fg, red: danger, green: good, amber: Qt.hsva(0.1, 0.62, 0.95, 1), violet: Qt.hsva(0.75, 0.5, 0.95, 1) })[name] ?? accent }

    /// From 0 to 1 between two points of the opening. As in shell/parts/Holo.qml.
    function ramp(from, to, a) {
        const t = Math.max(0, Math.min(1, (a - from) / (to - from)));
        return t * t * (3 - 2 * t);
    }
    function number(v, step, unit) {
        const n = Number(v).toFixed(step % 1 === 0 ? 0 : step * 10 % 1 === 0 ? 1 : 2);
        return !unit ? n : ["%", "x", "°"].includes(unit) ? n + unit : n + " " + unit;
    }
}
