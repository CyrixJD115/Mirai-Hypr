pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Bluetooth
import Quickshell.Services.Notifications
import qs.core
import qs.parts
import qs.widgets as W
import qs.services as II

// The power-up, once each login: the core lights up while the real parts of
// the desktop report in, then everything unfolds. A click ends it.
Scope {
    id: root
    property real t: 0            // seconds
    property bool running: false
    property bool counted: false
    readonly property bool full: Settings.o.startup === "full"
    readonly property real length: full ? 3.3 : 1.2
    readonly property real wake: full ? 2.56 : 0.7 // the chord in the sound

    // What reports in: name, whether it is there, what it says.
    readonly property var parts: [
        ["Hyprland", Hyprland.monitors.values.length > 0, Hyprland.monitors.values.length + (Hyprland.monitors.values.length === 1 ? " screen" : " screens")],
        ["Theme", !!Theme.pack, Theme.pack?.title ?? ""],
        ["Processor", Readings.r.cpu !== undefined, Readings.show("cpu") + "  " + Readings.show("heat")],
        ["Memory", Readings.r.memory !== undefined, Readings.show("memory")],
        ["Storage", Readings.r.disk !== undefined, Readings.show("disk")],
        ["Power", Sys.hasBattery ? Sys.charge > 0 : true, Sys.hasBattery ? Math.round(Sys.charge * 100) + "%" + (Sys.charging ? "  charging" : "") : "mains"],
        ["Sound", Audio.ready, Audio.muted ? "muted" : Math.round(Audio.volume * 100) + "%"],
        ["Network", Sys.wired || !!Sys.network, Sys.netName],
        ["Bluetooth", !!Bluetooth.defaultAdapter, Bluetooth.defaultAdapter?.enabled ? Bluetooth.devices.values.filter(d => d.connected).length + " connected" : "off"],
        ["Weather", II.Weather.all.some(w => w.ready), II.Weather.data?.temp ?? ""],
        ["Widgets", W.Widgets.list.length > 0, String(W.Widgets.list.length)]
    ]
    readonly property int up: parts.filter(p => p[1]).length

    readonly property string mark: Quickshell.env("XDG_RUNTIME_DIR") + "/furarchy-awake-" + (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ?? "x")
    FileView {
        id: seen
        path: root.mark
        printErrors: false
        onLoaded: root.end()                 // only the shell began again
        onLoadFailed: { setText("1"); if (Settings.o.motion && Settings.o.startup !== "none") root.begin(); else { root.end(); root.speak() } }
    }
    function begin() {
        if (running) return
        if (!Motion.panelMs) { end(); speak(); return }
        t = 0; running = true
        Readings.users++; counted = true
        if (full) Sounds.play("start"); else Sounds.play("panel-open")
    }
    function end() { t = length; running = false; Ui.awake = true; if (counted) { counted = false; Readings.users-- } }
    function speak() {
        const o = Settings.o
        if (o.voice === "off" || !o.voiceWords) return
        const h = Clock.h, w = II.Weather.data
        const said = {
            part: h < 5 ? "night" : h < 12 ? "morning" : h < 18 ? "afternoon" : "evening",
            time: Clock.hour + ":" + Clock.minute, date: Qt.formatDate(Clock.now, "dddd, MMMM d"),
            weather: w?.temp && !String(w.temp).startsWith("--") ? [w.description, w.temp].filter(s => s).join(", ") : "",
            battery: Sys.hasBattery ? "Battery at " + Math.round(Sys.charge * 100) + " percent" : "",
            theme: Theme.pack?.title ?? "", parts: up + " of " + parts.length + " systems ready"
        }
        // A sentence about something unknown is left out.
        const words = o.voiceWords.split(/(?<=[.!?])\s+/).map(s => { let gone = false; const r = s.replace(/\{(\w+)\}/g, (_, k) => { if (!said[k]) gone = true; return said[k] ?? "" }); return gone ? "" : r }).filter(s => s).join(" ")
        if (words) Quickshell.execDetached(["den", "voice", "say", words])
    }
    Connections {
        target: Motion
        function onPanelMsChanged() {
            if (!root.running || Motion.panelMs) return
            if (!Ui.awake) root.speak()
            root.end()
        }
    }
    FrameClock {
        fps: Motion.panelFps
        running: root.running
        durationMs: Math.round(root.length * 1000)
        onFrame: (seconds, elapsed) => {
            root.t = elapsed / 1000
            if (root.t >= root.wake && !Ui.awake) { Ui.awake = true; root.speak() }
            if (root.t >= root.length) root.end()
        }
    }
    IpcHandler {
        target: "startup"
        function play(): void { Ui.awake = false; root.begin() }
        function greet(): void { root.speak() }
    }

    Variants {
        model: root.running ? Quickshell.screens : []
        PanelWindow {
            id: win
            required property var modelData
            readonly property real t: root.t
            function span(a, b) { const v = Math.max(0, Math.min(1, (t - a) / (b - a))); return 1 - Math.pow(1 - v, 3) }
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "furarchy-startup"
            color: "transparent"
            readonly property real leaving: span(root.wake, root.length)
            Rectangle { anchors.fill: parent; color: Theme.ink; opacity: 1 - win.leaving }
            MouseArea { anchors.fill: parent; onClicked: { if (!Ui.awake) root.speak(); root.end() } }
            Item {
                anchors.fill: parent
                opacity: 1 - win.span(root.wake + 0.1, root.length)
                scale: 1 + win.leaving * 0.5
                // The horizon from which it all comes.
                Rectangle { anchors.centerIn: parent; width: parent.width * win.span(0, 0.7); height: 1; color: Qt.alpha(Theme.neon, 0.5 * (1 - win.span(0.5, 1.6))) }
                ShaderEffect {
                    id: core
                    readonly property var keys: ["cpu", "memory", "disk", "battery", "heat", "sound"]
                    readonly property var now: Array.from({ length: 8 }, (_, i) => (keys[i] ? Readings.level(keys[i]) : 0) * win.span(0.6 + i * 0.18, 1.6 + i * 0.18))
                    anchors.centerIn: parent
                    width: Math.min(parent.width, parent.height) * 0.62; height: width
                    property real count: root.full ? 6 : 3
                    property real open: win.span(0.12, root.wake * 0.8)
                    property real sound: 0.35 * Math.max(0, 1 - Math.abs(win.t - root.wake) * 4)
                    property real px: 1.6 / width
                    property vector4d va: Qt.vector4d(...now.slice(0, 4))
                    property vector4d vb: Qt.vector4d(...now.slice(4, 8))
                    readonly property real a: 5 * (1 - win.span(0, root.length)) // spin down into place
                    property vector4d aa: Qt.vector4d(a, 1.1 - a * 1.3, 2.2 + a * 0.8, 3.3 - a)
                    property vector4d ab: Qt.vector4d(4.4 + a, 5.5 - a * 0.7, 0, 0)
                    property color colA: Theme.neon
                    property color colB: Theme.peri
                    property color bad: Theme.rose
        property color warm: Theme.amber
                    property real alarms: 0
                    property real hot: 1
                    fragmentShader: Qt.resolvedUrl("../shaders/core.frag.qsb")
                }
                Image { source: Theme.logo; anchors.centerIn: parent; width: core.width * 0.17; height: width; fillMode: Image.PreserveAspectFit; mipmap: true; opacity: win.span(0.5, 1.3); scale: 0.7 + 0.3 * win.span(0.5, 1.3) }
                Column { // the parts, as they come
                    visible: root.full && Settings.o.startupParts
                    x: parent.width / 2 + core.width / 2 + 50; anchors.verticalCenter: parent.verticalCenter; spacing: 9
                    Repeater {
                        model: root.parts.length
                        Item {
                            id: row
                            required property int index
                            readonly property var p: root.parts[index]
                            readonly property real near: win.span(0.45 + index * 0.15, 0.75 + index * 0.15)
                            width: 270; height: 22; opacity: near; x: (1 - near) * 40
                            Rectangle { y: 3; width: 3; height: 14; color: row.p[1] ? Theme.neon : Theme.steel }
                            Label { x: 12; text: row.p[0].toUpperCase(); font.pixelSize: 10; track: 2 }
                            Label { anchors.right: parent.right; text: row.p[1] ? row.p[2] : "…"; font.pixelSize: 11; track: 0; color: row.p[1] ? Theme.fg : Theme.dim }
                            Rectangle { x: 12; y: 19; height: 1; width: (parent.width - 12) * row.near; color: Qt.alpha(Theme.neon, 0.25) }
                        }
                    }
                }
                Column {
                    visible: root.full
                    anchors { right: parent.horizontalCenter; rightMargin: core.width / 2 + 50; verticalCenter: parent.verticalCenter }
                    opacity: win.span(0.3, 0.8); spacing: 6
                    Label { anchors.right: parent.right; text: (Theme.pack?.title || "Mirai").toUpperCase(); width: 260; horizontalAlignment: Text.AlignRight; font.pixelSize: 26; font.weight: Font.Light; track: text.length > 10 ? 2 : 7; color: Theme.fg }
                    Label { anchors.right: parent.right; text: Math.min(root.up, Math.max(0, Math.floor((win.t - 0.45) / 0.15) + 1)) + " / " + root.parts.length + " SYSTEMS READY"; font.pixelSize: 10; track: 3; color: Theme.neon }
                    Trace { anchors.right: parent.right; width: 260 * win.span(0.4, 1.6) }
                }
            }
        }
    }
}
