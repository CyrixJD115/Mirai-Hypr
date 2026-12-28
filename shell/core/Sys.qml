pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Networking

// Cheap system readings: /proc every 3 s, everything else by event.
Singleton {
    id: root
    property real cpu: 0
    property real mem: 0
    property real disk: 0
    property string uptime: ""
    property string host: ""

    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery?.isLaptopBattery ?? false
    readonly property real charge: battery?.percentage ?? 0
    readonly property bool charging: !UPower.onBattery

    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var network: wifi?.networks.values.find(n => n.connected) ?? null
    readonly property bool wired: Networking.devices.values.some(d => d.type === DeviceType.Wired && d.connected)
    readonly property string netName: wired ? "Wired" : network ? network.name : Networking.wifiEnabled ? "No network" : "Wi-Fi off"

    property real maxLight: 0
    property real light: -1
    function setLight(v) {
        Quickshell.execDetached(["brightnessctl", "-q", "set", Math.round(Math.max(0.01, Math.min(1, v)) * 100) + "%"])
    }

    property var last: null
    function sample() { stat.reload(); memory.reload(); up.reload() }
    Timer { interval: 3000; repeat: true; running: true; triggeredOnStart: true; onTriggered: root.sample() }
    FileView {
        id: stat; path: "/proc/stat"
        onLoaded: {
            const v = text().split("\n")[0].trim().split(/\s+/).slice(1).map(Number)
            const idle = v[3] + v[4], total = v.slice(0, 8).reduce((a, b) => a + b, 0)
            if (root.last && total > root.last.total) root.cpu = 1 - (idle - root.last.idle) / (total - root.last.total)
            root.last = { idle, total }
        }
    }
    FileView {
        id: memory; path: "/proc/meminfo"
        onLoaded: {
            const kb = k => Number(text().match(new RegExp(k + ":\\s+(\\d+)"))?.[1] ?? 0)
            const total = kb("MemTotal")
            if (total) root.mem = 1 - kb("MemAvailable") / total
        }
    }
    FileView {
        id: up; path: "/proc/uptime"
        onLoaded: {
            const min = Math.floor(Number(text().split(" ")[0]) / 60)
            root.uptime = (min >= 1440 ? Math.floor(min / 1440) + "d " : "") + Math.floor(min / 60) % 24 + "h " + min % 60 + "m"
        }
    }
    FileView { path: "/etc/hostname"; onLoaded: root.host = text().trim() }
    Process {
        id: df; command: ["df", "--output=pcent", "/"]
        stdout: StdioCollector { onStreamFinished: root.disk = (Number(text.match(/(\d+)%/)?.[1]) || 0) / 100 }
    }
    Timer { interval: 300000; repeat: true; running: true; triggeredOnStart: true; onTriggered: df.running = true }

    readonly property string panel: "/sys/class/backlight/intel_backlight/"
    FileView { path: root.panel + "max_brightness"; onLoaded: root.maxLight = Number(text()) }
    FileView {
        path: root.panel + "brightness"; watchChanges: true
        onFileChanged: reload()
        onLoaded: if (root.maxLight) root.light = Number(text()) / root.maxLight
    }
    onMaxLightChanged: Qt.callLater(() => lightOnce.reload())
    FileView { id: lightOnce; path: root.panel + "brightness"; onLoaded: if (root.maxLight) root.light = Number(text()) / root.maxLight }
}
