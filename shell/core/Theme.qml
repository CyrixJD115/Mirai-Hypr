pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The active theme pack. Den (apps/den) finds the packs; edits to the active
// pack's colors.toml show at once.
Singleton {
    id: root
    property var packs: []
    // The last known one stays on until a new one has been read.
    property var pack: null
    function choose() {
        const hit = packs.find(p => p.name === Settings.o.theme)
        if (hit) { pack = hit; tries = 0 }
        else { if (!pack) pack = packs[0] ?? null; if (packs.length && tries++ < 3) refresh() }
    }
    property int tries: 0
    onPacksChanged: choose()
    Connections { target: Settings.o; function onThemeChanged() { root.tries = 0; root.choose() } }
    function logoFor(p) { return p?.logo ? fileUrl(p.logo) : Qt.resolvedUrl("../assets/mirai-mark.svg") }
    readonly property url logo: logoFor(pack)
    // A studio save may change the logo or cover without changing the ID.
    FileView {
        path: root.pack?.colorsFile?.replace(/colors\.toml$/, "theme.json") ?? ""
        watchChanges: true
        printErrors: false
        onFileChanged: root.refresh()
    }
    function fileUrl(path) {
        return path ? "file://" + path.split("/").map(part => encodeURIComponent(part)).join("/") : ""
    }
    readonly property string wallpaper: Settings.o.wallpaper || (pack?.wallpaper ?? "")
    // The halo is placed for the pack's own wallpaper only.
    readonly property var mark: pack && wallpaper === pack.wallpaper && pack.mark.length === 3 ? pack.mark : null
    readonly property string effect: pack?.effect ?? "none"
    function isLive(path) { return /\.(mp4|webm|mkv|gif)$/i.test(path) }
    // A picture for a moving one; Den makes it beside the file.
    function still(path) { return isLive(path) ? path.replace(/([^/]+)$/, ".$1.jpg") : path }

    property var live: null
    readonly property var c: Object.assign({}, pack?.colors ?? {}, live ?? {})
    function pick(key, fallback) { return c[key] ?? fallback }
    readonly property color neon: pick("accent", "#00E0F0")
    readonly property color peri: pick("blue", "#60A8F0")
    readonly property color amber: pick("orange", "#E08A3C")
    readonly property color rose: pick("red", "#F06A98")
    readonly property color violet: pick("magenta", "#9878E8")
    readonly property color mint: pick("green", "#00D8A8")
    readonly property color bg: pick("background", "#081020")
    readonly property color ink: pick("darker_background", "#000010")
    readonly property color fg: pick("foreground", "#E8F4FC")
    readonly property color steel: pick("muted", "#305070")
    readonly property color dim: Qt.tint(pick("dark_foreground", "#6C8CB4"), Qt.alpha(fg, 0.15))
    // The last third of a scale turns to amber, its end to red.
    function heat(tone, at, key) { return Readings.good.includes(key) ? tone : at > 0.9 ? rose : at > 0.62 ? Qt.tint(tone, Qt.alpha(amber, Math.min(1, (at - 0.62) / 0.14))) : tone }
    readonly property string font: Style.fonts.main // for widgets of one's own; the shell asks Appearance.font.family
    readonly property int fast: Settings.o.motion ? 160 : 0
    readonly property int slow: Settings.o.motion ? 260 : 0

    // Den commits the complete look in one write. Running "dress" before the
    // settings adapter had flushed could previously reapply the old colours.
    function use(name, wallpaper = "") {
        if (!name) return
        const args = ["den", "theme", name]
        if (wallpaper) args.push(wallpaper)
        Quickshell.execDetached(args)
    }
    function next() { const all = packs.filter(p => !p.auto); if (all.length) use(all[(all.indexOf(pack) + 1) % all.length].name) }
    function refresh() { lister.running = true }
    Process {
        id: lister
        running: true
        command: ["den", "packs"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.packs = JSON.parse(text) } catch (e) { console.warn("theme list:", e) } }
        }
    }
    onPackChanged: live = null
    FileView {
        path: root.pack?.colorsFile ?? ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const out = {}
            for (const line of text().split("\n")) {
                const m = line.match(/^\s*(\w+)\s*=\s*"(#[0-9A-Fa-f]{6,8})"/)
                if (m) out[m[1]] = m[2]
            }
            root.live = out
        }
    }
}
