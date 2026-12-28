import QtQuick
import Quickshell.Io
import qs.core
import qs.parts
import qs.addons

BarAddon {
    id: root
    property real down: 0
    property real up: 0
    property var last: null
    readonly property bool idle: opt("quiet") && down + up < 2048
    implicitWidth: idle ? 0 : 96
    opacity: idle ? 0 : 1
    Behavior on implicitWidth { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
    function show(n) {
        const u = opt("bits") ? ["b", "Kb", "Mb", "Gb"] : ["B", "K", "M", "G"]
        if (opt("bits")) n *= 8
        let i = 0
        while (n >= 1000 && i < 3) { n /= 1024; i++ }
        return (i && n < 10 ? n.toFixed(1) : Math.round(n)) + u[i]
    }
    FileView {
        id: file
        path: "/proc/net/dev"
        onLoaded: {
            let rx = 0, tx = 0
            for (const l of text().split("\n").slice(2)) {
                const [name, rest] = l.split(":")
                // Real cards only: a tunnel's bytes also go through one.
                if (!rest || !/^\s*(en|eth|wl|ww|usb)/.test(name)) continue
                const n = rest.trim().split(/\s+/)
                rx += Number(n[0]); tx += Number(n[8])
            }
            const now = Date.now()
            if (root.last) { const s = Math.max(0.2, (now - root.last.at) / 1000); root.down = Math.max(0, rx - root.last.rx) / s; root.up = Math.max(0, tx - root.last.tx) / s }
            root.last = { at: now, rx, tx }
        }
    }
    Timer { interval: 2000; running: true; repeat: true; onTriggered: file.reload() }
    Row {
        anchors.centerIn: parent; spacing: 8
        Repeater {
            model: [["↓", root.down, Theme.neon], ["↑", root.up, Theme.peri]]
            Row {
                required property var modelData
                spacing: 3
                Label { text: parent.modelData[0]; color: parent.modelData[2]; font.pixelSize: 11 }
                Label { width: 34; text: root.show(parent.modelData[1]); color: Theme.fg; font.pixelSize: 11 }
            }
        }
    }
}
