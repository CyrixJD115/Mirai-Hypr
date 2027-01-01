pragma Singleton
import QtQml
import QtQuick
import Quickshell
import Quickshell.Io

// From modern to futuristic: how round, lit, deep and quick everything is, and
// what it is written in. The table is style.json; den-core/src/style.rs reads it
// the same way for the programs (tests/style.sh compares them). Nothing asks "is
// the hologram on": it takes its number here, or asks for the one thing it means.
Singleton {
    id: root
    readonly property var o: Settings.o
    readonly property var table: {
        try {
            const all = JSON.parse(file.text())
            if (all.numbers && all.words && all.fonts && all.names) return good.table = all
            console.warn("core/style.json: something is missing")
        } catch (e) { console.warn("core/style.json:", e) }
        return good.table ?? { names: [], numbers: {}, words: {}, fonts: {} }
    }
    readonly property var good: ({}) // the last one that could be read, for when it is half written
    // Waited for: nothing may be drawn before it is there.
    FileView { id: file; path: Quickshell.shellPath("core/style.json"); blockLoading: true; watchChanges: true; onFileChanged: reload() }

    // Where the desktop stands, and where each part of the look does. An older
    // profile knows only on and off, and looks as it did.
    readonly property bool own: o.holoStyle >= 0
    readonly property real at: own ? Math.min(100, o.holoStyle) : o.hologram ? 100 : 0
    function place(own) { return own < 0 ? at : Math.min(100, own) }
    // They glide to a new place, once. The first one is where it begins.
    property bool settled: false
    function settle() { if (Settings.loaded) Qt.callLater(() => root.settled = true) }
    Component.onCompleted: { settle(); if (sans) needed = true }
    Connections { target: Settings; function onLoadedChanged() { root.settle() } }
    component Glide: Behavior { enabled: root.settled && Settings.o.motion; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    property real shape: place(o.styleShape); Glide on shape {}
    property real light: place(o.styleLight); Glide on light {}
    property real mesh: place(o.styleGrid); Glide on mesh {}
    property real glass: place(o.styleGlass); Glide on glass {}
    readonly property real moving: place(o.styleMotion)
    readonly property real type: place(o.styleType)

    // Between two points in a straight line; words keep what the last point said.
    function number(name, at) {
        const p = table.numbers[name] ?? []
        const next = p.findIndex(q => q[0] > at)
        if (next < 0) return p.length ? p[p.length - 1][1] : 0
        const a = p[Math.max(0, next - 1)], b = p[next]
        return b[0] > a[0] ? a[1] + (b[1] - a[1]) * Math.max(0, Math.min(1, (at - a[0]) / (b[0] - a[0]))) : b[1]
    }
    function word(name, at) {
        const p = table.words[name] ?? []
        for (let i = p.length - 1; i >= 0; i--) if (p[i][0] <= at) return p[i][1]
        return p[0]?.[1]
    }
    readonly property bool hologram: at >= 50                  // for whoever knows only on and off
    readonly property string name: table.names.reduce((best, n) => !best || Math.abs(n.at - at) < Math.abs(best.at - at) ? n : best, null)?.name ?? ""

    readonly property real radius: number("radius", shape)     // of a panel, px
    readonly property real cut: number("cut", shape)           // of its two cut corners, px
    readonly property bool ticks: o.holoFrame === "ticks"      // square, with brackets
    readonly property bool heavy: o.holoFrame === "heavy"
    readonly property bool filled: light < 20                  // what is on is filled; later it is lit
    readonly property real line: number("line", light) * Math.max(0, Math.min(3, o.holoLine))
    readonly property real glow: number("glow", light) * Math.max(0, Math.min(2, o.holoGlow))
    readonly property real icon: number("icon", light)
    readonly property real grid: o.holoDots ? number("grid", mesh) : 0
    readonly property real body: number("body", glass)
    readonly property real shade: number("shade", glass)       // raised, with the light from above
    readonly property real shadow: number("shadow", glass)
    readonly property int duration: Math.round(Math.max(120, Math.min(1200, number("duration", moving) * o.holoDuration / 520)))
    // Profiles from before the scale have "unfold" in the file, which nobody chose.
    readonly property string reveal: o.holoReveal === "auto" ? word("reveal", moving) ?? "fade" : own || o.hologram ? o.holoReveal : "fade"
    readonly property real track: number("track", type)        // between the letters of labels, px
    readonly property bool caps: word("caps", type) ?? true

    // What it is written in, by use. A font chosen under Letters wins: see Appearance.
    readonly property QtObject fonts: QtObject {
        readonly property string mono: root.table.fonts.mono ?? "JetBrainsMono Nerd Font"
        function of(use) { return root.table.fonts[root.word(use, root.type)] ?? mono }
        readonly property string main: of("main")
        readonly property string title: of("title")
        readonly property string reading: of("reading")
        readonly property string numbers: of("numbers")
        readonly property string label: of("label")
    }
    // The sans has plain capitals, and digits of one width each for numbers that change.
    function letters(family, numbers) { return family !== table.fonts.sans ? ({}) : numbers ? ({ ss04: 1, tnum: 1 }) : ({ ss04: 1 }) }
    // Its small letters are lower than those of the mono: a pixel more, and they read the same.
    function fit(family, px) { return family === table.fonts.sans && px < 20 ? px + 1 : px }
    // It comes with the shell. Only once it is needed: with a font of our own Qt draws all
    // letters without colours at their edges, and a desktop with one font is to stay as it was.
    readonly property bool sans: ["main", "title", "reading", "numbers", "label"].some(use => word(use, type) === "sans")
    property bool needed: false
    onSansChanged: if (sans) needed = true
    Instantiator {
        model: root.needed ? ["Light", "Regular", "Medium", "Bold"] : []
        delegate: FontLoader { required property string modelData; source: Qt.resolvedUrl("../assets/fonts/SpaceGrotesk-" + modelData + ".ttf") }
    }

    // How round something small is: `hard` at the futuristic end, `soft` at the
    // modern one, and between them never rounder than the panel it is in.
    function between(hard, soft) {
        const r = ticks ? 0 : radius
        return Math.max(hard, Math.min(soft * Math.sqrt(r / 24), r * Math.max(1, soft / 24)))
    }
    // What is quite round, as switches and chips are: from 12 on less and less.
    readonly property int pill: ticks ? 5 : radius >= 18 ? 9999 : Math.round(5 + 35 * Math.pow(radius / 18, 2))
    function round(px) { return between(Math.min(px, 2.5), px) }
    // From one value to another with the surfaces: 0 at the futuristic end.
    function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t) }
}
