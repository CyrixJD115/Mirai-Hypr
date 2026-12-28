import QtQuick
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    reads: true
    hears: opt("hears") || keys.includes("sound")
    readonly property real size: opt("size")
    readonly property var keys: Array.from({ length: opt("rings") }, (_, i) => opt("ring" + (i + 1)))
    implicitWidth: size + (opt("names") ? 170 : 0); implicitHeight: size
    property var now: Array(8).fill(0)
    property var turned: Array(8).fill(0).map((_, i) => i * 1.1)
    property real loud: 0
    readonly property real open: pulse.built
    readonly property int alarms: keys.reduce((a, k, i) => a + (Readings.alarm(k) ? 1 << i : 0), 0)
    function sync(s) {
        // Busier is faster, every other ring the other way round.
        const n = now.slice(), a = turned.slice()
        for (let i = 0; i < keys.length; ++i) {
            const v = Readings.level(keys[i])
            n[i] += (v - n[i]) * Math.min(1, s * 5)
            a[i] = (a[i] + (i % 2 ? -1 : 1) * s * opt("spin") * (0.08 + 1.6 * n[i] * n[i])) % 6.2831853
        }
        now = n; turned = a
        loud += (Readings.loud - loud) * Math.min(1, s * (Readings.loud > loud ? 18 : 6))
    }
    Pulse { id: pulse; buildSeconds: 1.6; behind: root.still; onBeat: s => root.sync(s) }
    // Without movement the numbers still count.
    Connections { target: Readings; enabled: !Motion.allowed; function onRChanged() { root.now = Array.from({ length: 8 }, (_, i) => Readings.level(root.keys[i] ?? "none")) } }
    ShaderEffect {
        width: root.size; height: root.size
        property real count: root.keys.length
        property real open: root.open
        property real sound: root.opt("hears") ? root.loud : 0
        property real px: 1.6 / width
        property vector4d va: Qt.vector4d(...root.now.slice(0, 4))
        property vector4d vb: Qt.vector4d(...root.now.slice(4, 8))
        property vector4d aa: Qt.vector4d(...root.turned.slice(0, 4))
        property vector4d ab: Qt.vector4d(...root.turned.slice(4, 8))
        property color colA: root.tone
        property color colB: Theme.peri
        property color bad: Theme.rose
        property color warm: Theme.amber
        property real alarms: root.alarms
        property real hot: root.opt("middle") === "none" ? 1 : 0.55
        fragmentShader: Qt.resolvedUrl("../../shaders/core.frag.qsb")
    }
    Column {
        visible: !["none", "fox"].includes(root.opt("middle"))
        opacity: root.open
        x: (root.size - width) / 2; y: (root.size - height) / 2
        readonly property bool time: root.opt("middle") === "time"
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: parent.time ? Clock.hour + ":" + Clock.minute : Readings.show(root.opt("middle")); font.pixelSize: Math.round(root.size * 0.078); font.weight: Font.Medium; track: 0; color: "white" }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: parent.time ? Qt.formatDate(Clock.now, "ddd d").toUpperCase() : (Readings.names[root.opt("middle")] ?? "").toUpperCase(); font.pixelSize: Math.round(Math.max(8, root.size * 0.026)); track: 2; color: Theme.fg }
    }
    Image { visible: root.opt("middle") === "fox"; source: Qt.resolvedUrl("../../assets/furarchy-mark.png"); width: root.size * 0.2; height: width; x: (root.size - width) / 2; y: x; fillMode: Image.PreserveAspectFit; mipmap: true; opacity: root.open }
    Column {
        visible: root.opt("names")
        x: root.size + 14; anchors.verticalCenter: parent.verticalCenter; spacing: 7
        Repeater {
            model: root.keys
            Item {
                required property string modelData
                required property int index
                width: 156; height: 24
                opacity: Math.max(0, Math.min(1, root.open * 2 - index * 0.14))
                readonly property color ink: Readings.alarm(modelData) ? Theme.rose : index % 3 === 2 ? Theme.peri : root.tone
                Rectangle { y: 4; width: 2; height: 16; color: parent.ink }
                Label { x: 10; text: (Readings.names[parent.modelData] ?? "").toUpperCase(); font.pixelSize: 9; track: 1.6 }
                Label { anchors.right: parent.right; text: Readings.show(parent.modelData); font.pixelSize: 11; track: 0; color: Theme.fg }
                Rectangle { x: 10; y: 18; width: parent.width - 10; height: 1; color: Qt.alpha(parent.ink, 0.2); Rectangle { height: 2; width: parent.width * (root.now[parent.parent.index] ?? 0); color: parent.parent.ink } }
            }
        }
    }
}
