pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Live numbers of this computer, from `den readings`. It only runs while
// something shows them: each of those counts itself in `users`.
Singleton {
    id: root
    property int users: 0
    property int pinned: 0 // over a game: goes on even while all else rests
    property var r: ({})
    property var past: ({}) // the last minute of each, 0 to 1
    readonly property var names: ({ cpu: "Processor", cores: "Cores", memory: "Memory", swap: "Swap", gpu: "Graphics", gpumem: "Video memory", disk: "Disk", read: "Reading", write: "Writing", down: "Download", up: "Upload", heat: "Heat", gpuheat: "Graphics heat", diskheat: "Disk heat", battery: "Battery", watts: "Power", fan: "Fans", volume: "Volume", light: "Brightness", sound: "Sound", load: "Load", seconds: "Seconds", minutes: "Minutes", hours: "Hours" })
    readonly property var short_: ({ cpu: "CPU", memory: "MEM", gpu: "GPU", gpumem: "VRAM", disk: "SSD", down: "DOWN", up: "UP", heat: "TEMP", battery: "PWR", fan: "FAN", volume: "VOL", sound: "AUDIO", gpuheat: "GPU T", diskheat: "SSD T", light: "LUX" })
    readonly property real loud: { const b = Live.bars; return b.length ? Math.min(1, b.reduce((a, v) => a + v, 0) / b.length / 60) : 0 }
    readonly property var good: ["battery", "volume", "light", "sound", "seconds", "minutes", "hours", "down", "up", "read", "write"] // much of it is no worry
    function flow(bytes) { return Math.min(1, Math.log10(1 + (bytes ?? 0) / 1024) / 5) } // 100 MB/s is full
    function level(key) {
        switch (key) {
        case "gpu": return r.gpu?.load ?? 0
        case "gpumem": return r.gpu?.memory ?? 0
        case "read": case "write": case "down": case "up": return flow(r[key])
        case "heat": return Math.max(0, Math.min(1, ((r.heat ?? 0) - 30) / 70))
        case "gpuheat": return Math.max(0, Math.min(1, ((r.gpu?.heat ?? 0) - 30) / 60))
        case "diskheat": return Math.max(0, Math.min(1, ((r.disk_heat ?? 0) - 20) / 60))
        case "watts": return Math.min(1, (r.watts ?? 0) / 100)
        case "fan": return Math.min(1, Math.max(0, ...(r.fans ?? [0])) / 6000)
        case "cores": return Math.max(0, ...(r.cores ?? [0]))
        case "load": return Math.min(1, (r.load ?? 0) / Math.max(1, r.cores?.length ?? 1))
        case "volume": return Audio.muted ? 0 : Math.min(1, Audio.volume)
        case "light": return Math.max(0, Sys.light)
        case "sound": return loud
        case "seconds": return Clock.s / 60
        case "minutes": return Clock.m / 60
        case "hours": return Clock.h / 24
        case "none": return 0
        }
        return r[key] ?? 0
    }
    function speed(b) { b = b ?? 0; return b < 1e3 ? Math.round(b) + " B/s" : b < 1e6 ? Math.round(b / 1e3) + " kB/s" : (b / 1e6).toFixed(1) + " MB/s" }
    function size(b) { b = b ?? 0; return b < 1e9 ? Math.round(b / 1e6) + " MB" : (b / 1e9).toFixed(1) + " GB" }
    function show(key) {
        switch (key) {
        case "read": case "write": case "down": case "up": return speed(r[key])
        case "heat": return Math.round(r.heat ?? 0) + "°C"
        case "gpuheat": return r.gpu?.heat ? Math.round(r.gpu.heat) + "°C" : "asleep"
        case "diskheat": return Math.round(r.disk_heat ?? 0) + "°C"
        case "watts": return (r.watts ?? 0).toFixed(1) + " W"
        case "fan": return Math.round(Math.max(0, ...(r.fans ?? [0]))) + " rpm"
        case "load": return (r.load ?? 0).toFixed(1)
        case "seconds": return Clock.second
        case "minutes": return Clock.minute
        case "hours": return Clock.hour
        }
        return Math.round(level(key) * 100) + "%"
    }
    // Too much of it is bad news; of battery and time it is not.
    function alarm(key) { return key === "battery" ? level(key) < 0.15 && !(r.charging ?? true) : ["cpu", "memory", "disk", "heat", "gpuheat", "diskheat", "gpumem"].includes(key) && level(key) > 0.93 }

    readonly property var kept: ["cpu", "memory", "gpu", "down", "up", "heat", "battery", "read", "write", "watts", "fan", "disk", "swap", "load", "gpumem", "gpuheat", "diskheat"]
    Process {
        running: root.users > 0 && (!Motion.resting || root.pinned > 0)
        command: ["den", "readings", String(Settings.o.readingsEvery)]
        stdout: SplitParser {
            onRead: line => {
                try { root.r = JSON.parse(line) } catch (e) { return }
                const p = {}
                for (const k of root.kept) p[k] = [...(root.past[k] ?? []).slice(-59), root.level(k)]
                root.past = p
            }
        }
    }
}
