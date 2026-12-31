pragma Singleton
import QtQml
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

    // ---- the style: where the desktop stands from modern to futuristic. What a
    // place looks like is in shell/core/style.json. The numbers glide when it changes ----
    /// For those who know only on and off. A shape asks for the numbers instead.
    readonly property bool hologram: o.hologram ?? true
    readonly property string reveal: o.reveal ?? "unfold"
    component Glide: Behavior { enabled: root.motion; NumberAnimation { duration: root.slow; easing.type: Easing.OutCubic } }
    /// Of a large frame, in pixels: how round it is, and how much of two corners is cut.
    property real radius: o.radius ?? 0
    property real cut: o.cut ?? 14
    /// 0 to 1, and more where the user wants more: how bright lines are, how much glows, how clear the grid is.
    property real beam: o.line ?? 1
    property real glow: o.glow ?? 1
    property real grid: o.grid ?? 1
    property real dots: o.dots ?? 1
    /// How much light there is on emblems and around them.
    property real icon: o.icon ?? 1
    /// 1 is raised and soft with a shadow, 0 is flat and dark.
    property real soft: o.shade ?? 0
    property real shadow: o.shadow ?? 0
    Glide on radius {}
    Glide on cut {}
    Glide on beam {}
    Glide on glow {}
    Glide on grid {}
    Glide on dots {}
    Glide on icon {}
    Glide on soft {}
    Glide on shadow {}
    readonly property bool heavy: o.heavy ?? false
    readonly property bool ticks: o.ticks ?? false
    /// How far the segments of rings are apart.
    readonly property real split: Math.min(1, icon * 2.5)
    /// What is on is filled, or from where light begins to count an outline that is lit. As in the shell.
    readonly property bool filled: icon < 0.16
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

    // Fonts by what they are for; the style says which. `Words` chooses among them.
    readonly property var fonts: { const all = o.fonts ?? {}; if (Object.values(all).some(f => f !== all.mono)) files.active = true; return all }
    /// The font to read is in the program. It is loaded once it is needed: see build.rs.
    readonly property Instantiator files: Instantiator {
        active: false
        model: ["Light", "Regular", "Medium", "Bold"]
        FontLoader { required property string modelData; source: "qrc:/art/SpaceGrotesk-" + modelData + ".font" }
    }
    /// Names and everything short, and long texts.
    readonly property string font: fonts.main ?? mono
    readonly property string reading: fonts.reading ?? mono
    readonly property string title: fonts.title ?? mono
    readonly property string numbers: fonts.numbers ?? mono
    /// Codes, paths and keys: letters of one width everywhere.
    readonly property string mono: fonts.mono ?? "JetBrainsMono Nerd Font"
    // Small labels: capitals with room between them, or simply words.
    readonly property string label: fonts.label ?? mono
    readonly property bool caps: o.caps ?? true
    readonly property real track: o.track ?? 1.4
    readonly property int labelWeight: caps ? Font.Normal : Font.Medium
    readonly property FontMetrics labels: FontMetrics { font { family: root.label; pixelSize: root.sized(11, root.label); weight: root.labelWeight; letterSpacing: root.track } }
    /// The size at which letters of this font look as large as those of the instruments do at `n`.
    function sized(n, family) { return family === mono || n >= 20 ? n : n + 1 }
    /// The font to read without the spurs on B, D and J; digits that count as wide as each other.
    function features(family, number) { return family === mono ? {} : number ? { ss04: 1, tnum: 1 } : { ss04: 1 } }
    /// How wide a label is, before it is there.
    function labelWide(words) { labels.font; return Math.ceil(labels.advanceWidth(caps ? words.toUpperCase() : words)) }
    /// The signs on buttons and beside names.
    readonly property string glyphs: "JetBrainsMono Nerd Font"
    readonly property string symbols: "Material Symbols Rounded"

    function fade(color, a) { return Qt.alpha(color, color.a * Math.max(0, Math.min(1, a))) }
    function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t) }
    /// How round something is that would be `r` where all is round: hardly, as a hologram.
    function round(r) { return Math.min(r, Math.max(2.5, radius), Math.max(2.5, r * Math.sqrt(radius / 24))) }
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
