import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.core
import qs.parts

// A gauge and its full reading. The open arc leaves room for a label even
// on the smallest dock, and the numbers stay upright on either edge.
Item {
    id: root
    required property var dock
    required property string metric
    implicitWidth: dock.size + 10
    implicitHeight: implicitWidth
    readonly property string key: metric === "ram" ? "memory" : metric === "temp" ? "heat" : metric
    readonly property var spec: ({
        cpu: ["CPU", "Processor", Theme.neon],
        memory: ["RAM", "Memory", Theme.violet],
        heat: ["°C", "CPU temperature", Theme.amber],
        disk: [dock.size >= 36 ? "DISK" : "DSK", "System disk", Theme.peri],
        battery: ["BAT", "Battery", Theme.mint],
        gpu: ["GPU", "Graphics", Theme.rose],
        fan: ["FAN", "Fastest fan", Qt.tint(Theme.amber, Qt.alpha(Theme.rose, 0.55))]
    })[key] ?? ["—", "Unknown meter", Theme.dim]

    // All meters and monitors share the existing sampler. Release it when
    // the dock hides. UPower already publishes battery changes by event.
    Loader {
        id: live
        active: root.visible && root.dock.visible !== false && root.dock.shown && root.key !== "battery" && !Motion.resting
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
    readonly property color tone: !known ? Theme.dim
        : (key === "battery" ? level < 0.15 && !Sys.charging : key !== "fan" && level > 0.93) ? Theme.rose : spec[2]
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
    function open() {
        Sounds.play("press")
        Quickshell.execDetached(["den", "open", page])
    }
    Accessible.role: Accessible.Button
    Accessible.name: spec[1] + " " + value + ", " + details + ". Open " + page
    Accessible.onPressAction: open()

    Rectangle {
        id: face
        anchors.centerIn: parent
        // DockStrip reserves ten extra pixels along its axis and pads the other.
        width: Math.max(root.width, root.height) - 4; height: width; radius: width / 2
        color: Qt.tint(Qt.alpha(Theme.ink, root.dock.cfg.design === "minimal" ? 0.86 : 0.28),
                       Qt.alpha(root.tone, area.pressed ? 0.25 : area.containsMouse ? 0.13 : 0.035))
        readonly property real stroke: Math.max(2, width * 0.06)
        readonly property real orbit: width / 2 - stroke
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: face.stroke; strokeColor: Qt.alpha(root.tone, 0.21)
                fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: face.radius; centerY: face.radius; radiusX: face.orbit; radiusY: face.orbit
                    startAngle: 135; sweepAngle: 270
                }
            }
            ShapePath {
                strokeWidth: face.stroke; strokeColor: root.level > 0 ? root.tone : "transparent"
                fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: face.radius; centerY: face.radius; radiusX: face.orbit; radiusY: face.orbit
                    startAngle: 135; sweepAngle: root.level * 270
                }
            }
        }
        Label {
            anchors { centerIn: parent; verticalCenterOffset: -Math.round(face.width * 0.055) }
            text: root.value; track: 0; color: root.known ? Theme.fg : Theme.dim
            font.bold: true; font.pixelSize: Math.floor(face.width * Math.min(0.34, 1.12 / text.length))
        }
        Label {
            anchors { centerIn: parent; verticalCenterOffset: Math.round(face.width * 0.29) }
            text: root.spec[0]; track: face.width > 44 && text.length < 4 ? 1 : 0; color: root.tone
            font.pixelSize: Math.max(8, Math.round(face.width * 0.19)); font.bold: true
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        property bool tip: false
        onContainsMouseChanged: {
            tip = false
            if (containsMouse) delay.restart()
            else delay.stop()
        }
        onClicked: { delay.stop(); tip = false; root.open() }
    }
    Timer { id: delay; interval: 320; onTriggered: area.tip = true }
    LazyLoader {
        active: area.tip && area.containsMouse && root.dock.shown
        PopupWindow {
            visible: true
            color: "transparent"
            implicitWidth: 244; implicitHeight: 98
            anchor {
                item: root
                readonly property int away: root.dock.side === "left" ? Edges.Right : root.dock.side === "right" ? Edges.Left : Edges.Top
                edges: away; gravity: away; adjustment: PopupAdjustment.Slide
            }
            Surface {
                anchors.fill: parent; anchors.margins: 8; radius: 14; cut: 10
                tone: root.tone; duration: Motion.paused ? 0 : Math.min(180, Motion.panelMs)
                Column {
                    anchors.centerIn: parent; width: parent.width - 32; spacing: 5
                    Item {
                        width: parent.width; height: 17
                        Label { text: root.spec[1]; color: Theme.fg; font.bold: true; track: 0; font.pixelSize: 12 }
                        Label {
                            anchors.right: parent.right; color: root.tone; track: 0; font.pixelSize: 12
                            text: root.value + (!root.known ? "" : root.key === "heat" ? " °C" : root.key === "fan" ? " RPM" : "")
                        }
                    }
                    Label { text: root.details; width: parent.width; track: 0; color: Theme.fg }
                    Label { text: "Open Den  →  " + root.page; track: 0; color: root.tone }
                }
            }
        }
    }
}
