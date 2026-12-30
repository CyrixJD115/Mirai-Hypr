import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import qs.core
import qs.panel
import qs.services
import qs.modules.common
import qs.modules.common.functions
import "../Made.js" as Made

// What the names in a part of one's own stand for. Only what is named is looked
// up, and only while `awake`; the last values stay on after that.
Item {
    id: root
    required property var part // { set }
    required property string screenName
    property var used: [] // names
    property bool awake: false
    property bool allowed: false // to run commands
    visible: false
    function uses(all) { return used.some(n => all.includes(n)) }

    // ---- the computer ----

    readonly property var percents: ["cpu", "memory", "swap", "gpu", "gpumem", "disk", "battery"]
    readonly property var plain: ["load", "heat", "gpuheat", "diskheat", "fan", "watts", "down", "up", "read", "write", "charging"]
    readonly property bool sampled: awake && !Motion.resting && uses([...percents, ...plain])
    property bool counted: false
    onSampledChanged: count()
    Component.onCompleted: count()
    Component.onDestruction: if (counted) Readings.users--
    function count() { if (sampled === counted) return; Readings.users += sampled ? 1 : -1; counted = sampled; last = 0 }
    // Each change draws the panel for a moment: every other second is enough.
    property var r: ({})
    property var past: ({})
    property double last: 0
    Connections {
        target: Readings
        enabled: root.counted
        function onPastChanged() { if (Date.now() - root.last < 1700) return; root.last = Date.now(); root.r = Readings.r; root.past = Readings.past }
    }
    function raw(name) {
        switch (name) {
        case "gpu": return r.gpu?.load
        case "gpumem": return r.gpu?.memory
        case "gpuheat": return r.gpu?.heat || undefined
        case "diskheat": return r.disk_heat || undefined
        case "heat": return r.heat || undefined
        case "fan": return r.fans?.length ? Math.max(...r.fans) : undefined
        case "battery": return Sys.hasBattery ? r.battery : undefined
        case "charging": return Sys.hasBattery ? r.charging : undefined
        case "watts": return r.watts || undefined
        }
        return r[name]
    }

    // ---- the rest ----

    readonly property bool timed: awake && uses(["time", "date"])
    property bool quick: false // some format shows seconds
    SystemClock { id: clock; enabled: root.timed; precision: root.quick ? SystemClock.Seconds : SystemClock.Minutes }
    readonly property var player: uses(["song", "artist", "playing"]) ? MprisController.activePlayer : null
    readonly property string song: player ? StringUtils.cleanMusicTitle(player.trackTitle ?? "") || (player.trackTitle ?? "") : ""
    readonly property var monitor: uses(["workspace"]) ? Hyprland.monitors.values.find(m => m.name === root.screenName) ?? null : null
    readonly property var window: uses(["window", "app"]) && ToplevelManager.activeToplevel?.activated ? ToplevelManager.activeToplevel : null
    readonly property var sky: uses(["weather", "temp"]) && Weather.data?.ready ? Weather.data : null

    // ---- what a command prints ----

    readonly property string reads: String(Panels.partOpt(part, "reads") ?? "").trim()
    readonly property real every: Math.max(1, Panels.partOpt(part, "every") ?? 30) * 1000
    readonly property bool asks: allowed && reads !== ""
    property var out: null
    property string trouble: ""
    property double asked: 0
    onReadsChanged: { out = null; trouble = ""; asked = 0; look() }
    onAsksChanged: look()
    onAwakeChanged: look()
    readonly property string given: JSON.stringify(values())
    onGivenChanged: { asked = 0; look() }
    /// The offered options, for commands: "OWN_CITY=Oslo".
    function values() { return Own.options(part).map(o => "OWN_" + o.key.slice(4).toUpperCase() + "=" + Own.value(part, o.key)) }
    function line(command) { return ["env", ...values(), "sh", "-c", command] }
    function look() { if (asks && awake && !job.running && Date.now() - asked >= every - 100) go() }
    function go() {
        if (!asks || job.running) return
        asked = Date.now()
        job.of = reads + given
        job.command = ["timeout", "-k", "2", "10", ...line(reads)] // its own limit: one that hangs does not stay
        job.running = true
    }
    Timer { interval: root.every; repeat: true; running: root.asks && root.awake; onTriggered: root.look() }
    Process {
        id: job
        property string of: ""
        stdout: StdioCollector { id: text }
        stderr: StdioCollector { id: errors }
        onExited: code => {
            if (of !== root.reads + root.given) { root.asked = 0; return Qt.callLater(root.look) } // it is another one now
            root.trouble = code === 0 ? "" : code === 124 ? "It took longer than ten seconds" : errors.text.trim().slice(0, 600) || "It ended with " + code
            const now = Made.answer(text.text)
            root.out = code === 0 || now.lines.length ? now : null
        }
    }

    // ---- by name ----

    function known(name) {
        if (name === "out" || name.startsWith("out.")) return Made.pick(out, name) !== undefined
        if (name.startsWith(Own.mark)) return Own.value(part, name) !== undefined
        if (percents.includes(name) || plain.includes(name)) return raw(name) !== undefined
        switch (name) {
        case "volume": case "muted": return Audio.ready
        case "light": return Sys.light >= 0
        case "song": return song !== ""
        case "artist": return !!player?.trackArtist
        case "workspace": return !!monitor?.activeWorkspace
        case "window": case "app": return !!window
        case "weather": case "temp": return !!sky
        }
        return ["time", "date", "playing"].includes(name)
    }
    function number(name) {
        if (name === "out" || name.startsWith("out.")) return Made.numberOf(Made.pick(out, name))
        if (name.startsWith(Own.mark)) { const v = Own.value(part, name); return typeof v === "number" ? v : typeof v === "string" ? Made.numberOf(v) : NaN }
        if (percents.includes(name)) return Math.round((raw(name) ?? NaN) * 100)
        if (name === "charging") return NaN
        if (plain.includes(name)) return raw(name) ?? NaN
        switch (name) {
        case "volume": return Audio.muted ? 0 : Math.round(Audio.volume * 100)
        case "light": return Math.round(Sys.light * 100)
        case "workspace": return monitor?.activeWorkspace?.id ?? NaN
        case "temp": return Made.numberOf(sky?.temp)
        }
        return NaN
    }
    function text(name, format) {
        const round = /^\d$/.test(format ?? "")
        if (round) { const n = number(name); return isNaN(n) ? Made.NOTHING : n.toFixed(Number(format)) }
        if (name === "out" || name.startsWith("out.")) return Made.pick(out, name) ?? Made.NOTHING
        if (name.startsWith(Own.mark)) return String(Own.value(part, name))
        switch (name) {
        case "cpu": case "memory": case "swap": case "gpu": case "gpumem": case "disk": case "battery": case "volume": case "light": return number(name) + "%"
        case "heat": case "gpuheat": case "diskheat": return Math.round(raw(name)) + "°"
        case "fan": return Math.round(raw(name)) + " rpm"
        case "watts": return raw(name).toFixed(1) + " W"
        case "load": return raw(name).toFixed(1)
        case "down": case "up": case "read": case "write": return Readings.speed(raw(name))
        case "charging": return raw(name) ? "yes" : "no"
        case "muted": return Audio.muted ? "yes" : "no"
        case "playing": return player?.playbackState === MprisPlaybackState.Playing ? "yes" : "no"
        case "time": return Qt.locale().toString(clock.date, format || Config.options.time.format)
        case "date": return Qt.locale().toString(clock.date, format || Config.options.time.dateFormat)
        case "song": return song
        case "artist": return player?.trackArtist ?? ""
        case "workspace": return monitor?.activeWorkspace?.name ?? ""
        case "window": return window?.title ?? ""
        case "app": return window ? DesktopEntries.heuristicLookup(window.appId)?.name || window.appId : ""
        case "weather": return sky?.description ?? ""
        case "temp": return sky?.temp ?? ""
        }
        return ""
    }
    /// The last minute of a reading. It is kept as its level, whose ends differ.
    function history(name, from, to) {
        const all = past[name] ?? [], [low, high] = percents.includes(name) ? [0, 100] : ({ heat: [30, 100], gpuheat: [30, 90], diskheat: [20, 80] })[name] ?? [from, to]
        return low === from && high === to ? all : all.map(v => (low + v * (high - low) - from) / ((to - from) || 1))
    }
    /// From 0 to 1, for gauges; NaN while it is not known.
    function level(name, from, to) {
        if (!known(name)) return NaN
        if (from === 0 && to === 100) {
            if (["down", "up", "read", "write"].includes(name)) return Readings.flow(raw(name))
            if (["fan", "watts", "load"].includes(name)) return Readings.level(name)
        }
        const n = number(name)
        return isNaN(n) || from === to ? NaN : Math.max(0, Math.min(1, (n - from) / (to - from)))
    }
}
