import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.core
import qs.parts

// One reading as a gauge, with the rest of it on hover. The open arc leaves room
// for a label also on a thin panel, and the numbers stay upright on every edge.
BitPart {
    id: root
    readonly property string key: opt("metric")
    readonly property real size: Math.max(18, Math.round(Math.min(host.thick - 4, host.icon + 8)))
    implicitWidth: size
    implicitHeight: size
    readonly property var spec: ({
        cpu: ["CPU", "Processor", Theme.neon],
        memory: ["RAM", "Memory", Theme.violet],
        heat: ["°C", "CPU temperature", Theme.amber],
        disk: [size >= 46 ? "DISK" : "DSK", "System disk", Theme.peri],
        battery: ["BAT", "Battery", Theme.mint],
        gpu: ["GPU", "Graphics", Theme.rose],
        fan: ["FAN", "Fastest fan", Qt.tint(Theme.amber, Qt.alpha(Theme.rose, 0.55))]
    })[key] ?? ["—", "Unknown meter", Theme.dim]
    readonly property color mine: opt("tone") === "accent" ? spec[2] : tone

    // All meters and monitors share the existing sampler. Release it when
    // the dock hides. UPower already publishes battery changes by event.
    Loader {
        id: live
        active: root.host.awake && root.key !== "battery" && !Motion.resting
        sourceComponent: Item {
            readonly property bool fresh: expiry.running
            Component.onCompleted: { if (Readings.users > 0) expiry.start(); Readings.users++ }
            Component.onDestruction: Readings.users--
            Connections { target: Readings; function onRChanged() { expiry.restart() } }
            Timer { id: expiry; interval: Math.max(3000, Settings.o.readingsEvery * 2500) }
        }
    }
    readonly property var r: live.item?.fresh ? Readings.r : ({})
    readonly property real raw: {
        switch (key) {
        case "battery": return Sys.hasBattery ? Sys.charge : NaN
        case "cpu": return r.cpu ?? NaN
        case "memory": return r.memory_total > 0 ? r.memory : NaN
        case "disk": return r.disk_free > 0 || r.disk > 0 ? r.disk : NaN
        case "heat": return r.heat > 0 ? r.heat : NaN
        case "fan": return r.fans?.length ? Math.max(...r.fans) : NaN
        // Intel's clock ratio in den readings is not GPU utilization.
        case "gpu": return r.gpu?.awake && r.gpu.name && r.gpu.name !== "Intel" ? r.gpu.load : NaN
        }
        return NaN
    }
    readonly property bool known: Number.isFinite(raw) && raw >= 0
    readonly property real level: !known ? 0 : Math.min(1, key === "heat" ? raw / 100 : key === "fan" ? raw / 6000 : raw)
    readonly property color ink: !known ? Theme.dim
        : (key === "battery" ? level < 0.15 && !Sys.charging : key !== "fan" && level > 0.93) ? Theme.rose : mine
    readonly property string value: !known ? "—" : key === "heat" ? Math.round(raw).toString()
        : key === "fan" ? Math.round(raw).toString() : Math.round(level * 100) + "%"
    readonly property string details: {
        if (!known) return key === "battery" ? "No battery detected" : Motion.resting ? "Paused while gaming" : "Reading unavailable"
        switch (key) {
        case "cpu": return [r.cores?.length ? r.cores.length + " threads" : "", r.speed > 0 ? r.speed.toFixed(2) + " GHz" : ""].filter(Boolean).join("  ·  ")
        case "memory": return Readings.size(r.memory_used) + " of " + Readings.size(r.memory_total) + " used"
        case "disk": return Readings.size(r.disk_free) + " free on /"
        case "battery": return Sys.charging ? "Plugged in" : "On battery"
        case "gpu": return r.gpu.name
        case "fan": return r.fans.map(Math.round).join("  /  ") + " RPM"
        case "heat": return r.fans?.length ? "Fastest fan  ·  " + Math.round(Math.max(...r.fans)) + " RPM" : "CPU temperature sensor"
        }
        return ""
    }
    readonly property string page: key === "battery" ? "Power" : ["gpu", "heat", "fan"].includes(key) ? "Gaming" : "Home"
    onClicked: button => { if (button === Qt.LeftButton) open() }
    function open() { Quickshell.execDetached(["den", "open", page]) }
    Accessible.role: Accessible.Button
    Accessible.name: spec[1] + " " + value + ", " + details + ". Open " + page
    Accessible.onPressAction: open()

    // It moves with the reading, and only then.
    // Each step draws the whole panel anew: few of them, and none for what nobody would see.
    property real drawn: 0
    property real from: 0
    Component.onCompleted: drawn = level
    onLevelChanged: {
        run.stop()
        from = drawn
        if (host.awake && Settings.o.motion && Theme.slow > 0 && Math.abs(level - drawn) * 270 * face.orbit / 57 > 1.5) run.start()
        else drawn = level
    }
    FrameClock {
        id: run
        fps: 25; durationMs: Theme.slow * 1.2
        onFrame: (seconds, elapsed) => {
            const at = Math.min(1, elapsed / durationMs)
            root.drawn = root.from + (root.level - root.from) * (1 - Math.pow(1 - at, 3))
            if (at >= 1) stop()
        }
    }

    Rectangle {
        id: face
        anchors.centerIn: parent
        width: root.size; height: width; radius: width / 2
        color: Qt.tint(Qt.alpha(Theme.ink, 0.28), Qt.alpha(root.ink, root.pointed ? 0.13 : 0.035))
        Behavior on color { ColorAnimation { duration: Theme.fast } }
        readonly property real stroke: Math.max(2, width * 0.06)
        readonly property real orbit: width / 2 - stroke
        readonly property bool words: width >= 34 // a label below the number
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: face.stroke; strokeColor: Qt.alpha(root.ink, 0.21)
                fillColor: "transparent"; capStyle: Settings.o.hologram ? ShapePath.FlatCap : ShapePath.RoundCap
                PathAngleArc { centerX: face.radius; centerY: face.radius; radiusX: face.orbit; radiusY: face.orbit; startAngle: 135; sweepAngle: 270 }
            }
            ShapePath {
                strokeWidth: face.stroke; strokeColor: root.drawn > 0 ? root.ink : "transparent"
                fillColor: "transparent"; capStyle: Settings.o.hologram ? ShapePath.FlatCap : ShapePath.RoundCap
                PathAngleArc { centerX: face.radius; centerY: face.radius; radiusX: face.orbit; radiusY: face.orbit; startAngle: 135; sweepAngle: root.drawn * 270 }
            }
        }
        Label {
            anchors { centerIn: parent; verticalCenterOffset: face.words ? -Math.round(face.width * 0.055) : 0 }
            text: face.words ? root.value : root.value.replace("%", ""); track: 0; color: root.known ? Theme.fg : Theme.dim
            font.bold: true; font.pixelSize: Math.max(7, Math.floor(face.width * Math.min(face.words ? 0.34 : 0.42, 1.12 / text.length)))
        }
        Label {
            visible: face.words
            anchors { centerIn: parent; verticalCenterOffset: Math.round(face.width * 0.29) }
            text: root.spec[0]; track: face.width > 44 && text.length < 4 ? 1 : 0; color: root.ink
            font.pixelSize: Math.max(7, Math.round(face.width * 0.19)); font.bold: true
        }
    }
    BitPopup {
        target: root; wanted: root.curious; tone: root.ink; wait: 320
        Column {
            spacing: 5
            Item {
                width: 212; height: 17
                Label { text: root.spec[1]; color: Theme.fg; font.bold: true; track: 0; font.pixelSize: 12 }
                Label {
                    anchors.right: parent.right; color: root.ink; track: 0; font.pixelSize: 12
                    text: root.value + (!root.known ? "" : root.key === "heat" ? " °C" : root.key === "fan" ? " RPM" : "")
                }
            }
            Label { text: root.details; width: 212; track: 0; color: Theme.fg }
            Label { text: "Open Den  →  " + root.page; track: 0; color: root.ink }
        }
    }
}
